class_name FireStateService
extends RefCounted

# Fuoco acceso in un edificio (2026-11-28, incendio negli edifici — richiesta utente): un edificio può prendere fuoco solo
# se ha brace o fiamma accesa. Regola unica, letta dall'indice del rischio (FireRiskIndex) per scegliere l'edificio che
# brucia il giorno dell'incendio.
#   - fiamma: qualcuno ci sta facendo una ricetta che brucia combustibile (Building.smoking_now, ProductionService.
#     refresh_smoking: affumicatoio, guaritore, vasaio, forno);
#   - brace: casa riscaldata oggi (Building.heated_today, HouseHeatingService), oppure una cottura finita da meno di
#     EMBERS_AFTER_BURNING_DAYS (Building.fire_last_burning_day, aggiornato da note_burning).
# Solo gli edifici con BuildingRules.fire_risk_per_year > 0, completi, in servizio e che non stanno già bruciando.

# Braci dopo una cottura: lo stesso margine della vista 3D (GameStateReader, HEARTH_EMBERS_AFTER_COOKING_DAYS).
const EMBERS_AFTER_BURNING_DAYS: float = 0.25


static func can_catch_fire(building: Building) -> bool:
	return building != null and building.rules != null and building.rules.fire_risk_per_year > 0.0 \
		and building.is_complete and not building.is_demolished and not building.is_marked_for_demolition \
		and not building.is_rubble() and building.fire_level <= 0.0


# true con brace o fiamma accesa adesso (`now`: momento di gioco in giorni).
static func is_lit(building: Building, now: float) -> bool:
	if not can_catch_fire(building):
		return false
	if building.smoking_now or building.heated_today:
		return true
	return now - building.fire_last_burning_day < EMBERS_AFTER_BURNING_DAYS


# Ricorda quando ogni edificio ha avuto la fiamma l'ultima volta (per le braci): una volta al secondo, dopo
# ProductionService.refresh_smoking.
static func note_burning(world: World, now: float) -> void:
	for building in world.buildings:
		if building.smoking_now:
			building.fire_last_burning_day = now
