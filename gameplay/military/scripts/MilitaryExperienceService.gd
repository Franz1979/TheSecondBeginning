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
# Razzia fermata dalle mura (2026-12-06, passo 2c, valore deciso dall'utente: come "Mostrati in forze" riuscito).
const WALLS_HELD_GAIN: float = 8.0
# Scontro (2026-12-07, passo 2a, valori decisi dall'utente; al posto del +10, non in aggiunta): razzia con combattimento
# +15, razzia respinta combattendo (a mani vuote e senza rapiti) +20.
const RAID_FOUGHT_GAIN: float = 15.0
const REPELLED_BY_FIGHT_GAIN: float = 20.0
# Banda fuggita davanti allo schieramento (2026-12-12, Mostrati in forze): come le mura che tengono.
const SHOW_FORCE_GAIN: float = 8.0
# Chiave della serie nella storia delle statistiche (GameData.village_influence_snapshots, accanto ai tipi di influenza):
# un int fuori dai valori di InfluenceService.InfluenceType.
const SNAPSHOT_KEY: int = 100
# Fondo scala della barra nella scheda 🛡️ (provvisorio: niente soglie decise ancora; il valore non ha tetto).
const BAR_MAX: float = 100.0


# Il villaggio razziato: quello del centro verso cui vanno le bande (VisitorService.find_village_center).
static func add_raid_suffered(world: World) -> void:
	_add(world, RAID_SUFFERED_GAIN, "la razzia subita")


# Le mura hanno fermato la banda (BandVisitService.tick, pazienza finita davanti al varco).
static func add_walls_held(world: World) -> void:
	_add(world, WALLS_HELD_GAIN, "le mura che hanno tenuto")


static func add_raid_fought(world: World) -> void:
	_add(world, RAID_FOUGHT_GAIN, "la razzia combattuta")


static func add_repelled_by_fight(world: World) -> void:
	_add(world, REPELLED_BY_FIGHT_GAIN, "la razzia respinta combattendo")


static func add_show_force(world: World) -> void:
	_add(world, SHOW_FORCE_GAIN, "la banda fuggita davanti allo schieramento")


# Esito di una banda (2026-12-13, raduno passo 3): la banda attaccata mentre se ne va può cambiare esito dopo la prima
# partenza; si aggiunge solo la differenza rispetto a quanto quella banda ha già dato (band_combat[APPLIED_KEY]).
const APPLIED_KEY := "xp_applied"


static func add_for_band(world: World, party: VisitorParty, amount: float, reason: String) -> void:
	var applied := float(party.band_combat.get(APPLIED_KEY, 0.0))
	if amount <= applied:
		return
	party.band_combat[APPLIED_KEY] = amount
	_add(world, amount - applied, reason)


static func _add(world: World, amount: float, reason: String) -> void:
	var center := VisitorService.find_village_center(world)
	if center == null:
		return
	var village := VillageService.find_village_by_center(GameSettings.active_human_folk, center.id)
	if village == null:
		return
	village.add_military_experience(amount)
	DebugLogging.print_event("[MILITARY] %s: esperienza militare +%.0f per %s (ora %.0f)." % [
		village.get_display_name(), amount, reason, village.military_experience])
