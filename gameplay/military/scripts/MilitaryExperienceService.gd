class_name MilitaryExperienceService
extends RefCounted

# Esperienza militare del villaggio (2026-12-05, richiesta utente — filone militare): un valore del villaggio come le
# influenze politica, culturale e religiosa (Village.military_experience, il popolo è la somma dei villaggi), ma cresce
# SOLO con gli avvenimenti, mai con gli edifici. Tenuta fuori da InfluenceService.InfluenceType perché quei tipi sono
# raggi degli edifici (cerchi sulla mappa, case coperte). Oggi l'unico avvenimento è la razzia subita; poi razzia
# respinta, banda convinta ad andarsene, scontro vinto. Servirà a sbloccare comportamenti, non come moltiplicatore.
# Stateless.

# Razzia subita (con o senza bottino): si impara anche perdendo.
const RAID_SUFFERED_GAIN: float = 10.0
# Chiave della serie nella storia delle statistiche (GameData.village_influence_snapshots, accanto ai tipi di influenza):
# un int fuori dai valori di InfluenceService.InfluenceType.
const SNAPSHOT_KEY: int = 100
# Fondo scala della barra nella scheda 🛡️ (provvisorio: niente soglie decise ancora; il valore non ha tetto).
const BAR_MAX: float = 100.0


# Il villaggio razziato: quello del centro verso cui vanno le bande (VisitorService.find_village_center).
static func add_raid_suffered(world: World) -> void:
	var center := VisitorService.find_village_center(world)
	if center == null:
		return
	var village := VillageService.find_village_by_center(GameSettings.active_human_folk, center.id)
	if village == null:
		return
	village.add_military_experience(RAID_SUFFERED_GAIN)
	DebugLogging.print_event("[MILITARY] %s: esperienza militare +%.0f per la razzia subita (ora %.0f)." % [
		village.get_display_name(), RAID_SUFFERED_GAIN, village.military_experience])
