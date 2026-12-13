class_name TerritoryRules
extends Resource

# Regole del territorio dei villaggi (2026-12-12, richiesta utente — passo 4 del territorio). Dati in
# res://simulation/data/territory/territory_rules.tres, letti da VillageTerritoryService.
#
# Allargamento oltre l'elastico in base al valore d'influenza del villaggio (ogni tipo col suo valore): tabella a righe,
# crescita CONTINUA (interpolata tra due righe), ferma all'ultima riga. Volutamente piccolo: il confine lo fanno gli
# edifici, l'influenza aggiunge poche microcelle.

@export_group("Allargamento")
## Valori d'influenza delle righe, crescenti.
@export var extension_influence: PackedFloat32Array = PackedFloat32Array([0.0, 100.0, 500.0, 1000.0, 2500.0, 5000.0, 10000.0])
## Microcelle di allargamento per ogni riga (stessa lunghezza di extension_influence).
@export var extension_microcells: PackedFloat32Array = PackedFloat32Array([0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
## Anni in cui la terra presa con l'allargamento resta "recente" (fascia più chiara sul layer); poi si consolida. 0 = mai.
@export var recent_years: int = 5


func get_extension(influence: float) -> float:
	var count := mini(extension_influence.size(), extension_microcells.size())
	if count == 0:
		return 0.0
	if influence <= extension_influence[0]:
		return extension_microcells[0]
	for i in range(1, count):
		if influence <= extension_influence[i]:
			var from := extension_influence[i - 1]
			var span := extension_influence[i] - from
			var weight := (influence - from) / span if span > 0.0 else 1.0
			return lerpf(extension_microcells[i - 1], extension_microcells[i], weight)
	return extension_microcells[count - 1]
