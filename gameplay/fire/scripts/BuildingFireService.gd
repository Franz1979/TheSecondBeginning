class_name BuildingFireService
extends RefCounted

# Incendio negli edifici (2026-11-28, richiesta utente — passo 1: il fuoco si accende e brucia, nessuno lo spegne ancora).
# Stateless, funzioni statiche. Girato ogni secondo reale da GameSimulation.tick_second con il momento di gioco `now` (in
# giorni), così tiene il passo con ogni velocità dell'orologio.
#
#   - ACCENSIONE: il regista annuale estrae il giorno (BuildingFireEvent); quel giorno GameData.building_fire_pending si
#     accende e qui, una volta per ora di gioco, si sceglie un edificio acceso (FireRiskIndex.pick_lit_building). Se non ce
#     n'è nessuno si riprova l'ora dopo, anche nei giorni seguenti. Dal debug: ignite su un edificio qualunque.
#   - CRESCITA: Building.fire_level da 0 a 100, che accelera: metà del tempo nella fase di principio (0-30), il 30% nella
#     piena (30-70), il 20% nella devastante (70-100). Tempo totale: BuildingRules.fire_burn_days.
#   - DANNO: ogni livello in più toglie la stessa percentuale di max_durability (Integrità).
#   - PROPAGAZIONE (passo 4): solo nella fase devastante, ogni ora di gioco ogni edificio entro SPREAD_DISTANCE
#     microcelle dal bordo (anche in un'altra macrocella) ha SPREAD_CHANCE_PER_HOUR di prendere fuoco, tranne quelli
#     BuildingRules.non_flammable. Il nuovo fuoco parte da 0 con l'allarme immediato (sono tutti lì).
#   - ANNERITO (passo 5): Building.fire_scorch ricorda l'Integrità tolta dal fuoco; la riparazione la rimette per prima e
#     l'annerito cala man mano (RepairAction). Spento il fuoco la riparazione parte subito, anche sopra la soglia. Scuro in
#     proporzione (scorch_ratio: metà Integrità bruciata = nero pieno); macerie del fuoco sempre scure.
#   - FINE: a Integrità zero (o a 100) l'edificio crolla: brucia la percentuale del livello raggiunto di ciò che c'è dentro,
#     il resto cade a terra (BuildingLifecycleService.collapse con keep_contents), macerie con origine "fuoco".
#   - ALLARME (passo 2a): il fumo si vede subito, ma l'allarme arriva quando qualcuno se ne accorge. Il fuoco deve prima
#     farsi notare (2026-11-28, richiesta utente: prima veniva preso sempre a 0,5): chi è sveglio se ne accorge da
#     NOTICE_LEVEL_AWAKE, dentro l'edificio o entro DISCOVERY_RADIUS della fase (5 principio, 20 pieno, tutto il villaggio
#     devastante); chi dorme dentro solo da NOTICE_LEVEL_ASLEEP, fuori mai. Il più vicino grida (alarm_sound_emitter,
#     fire_alarm.wav) e parte la notifica gialla.

const START_LEVEL: float = 0.5
const MAX_LEVEL: float = 100.0
# Limiti superiori delle fasi e quota del tempo totale passata in ciascuna (accelera).
const PHASE_LIMITS: Array[float] = [30.0, 70.0, 100.0]
const PHASE_TIME_SHARES: Array[float] = [0.5, 0.3, 0.2]
const PENDING_CHECK_INTERVAL_DAYS: float = 1.0 / 24.0
# Ridisegno della cella ogni volta che il livello passa una decina (fiamme e fumo crescono a gradini).
const REDRAW_STEP: float = 10.0
# Distanza (microcelle, dal bordo dell'edificio) entro cui chi è sveglio si accorge del fuoco, per fase. INF = tutti.
const DISCOVERY_RADIUS: Array[float] = [5.0, 20.0, INF]
# Livello da cui il fuoco si nota: da svegli (circa 2 ore di gioco) e per chi dorme dentro (circa 5-7 ore).
const NOTICE_LEVEL_AWAKE: float = 2.0
const NOTICE_LEVEL_ASLEEP: float = 5.0
# Propagazione ai vicini (passo 4).
const SPREAD_DISTANCE: float = 2.0
const SPREAD_CHANCE_PER_HOUR: float = 0.01
const HOURS_PER_DAY: float = 24.0
# Annerito: quota d'Integrità bruciata che dà il nero pieno, minimo visibile, nero delle macerie del fuoco, gradini di ridisegno.
const SCORCH_FULL_RATIO: float = 0.5
const SCORCH_MIN_VISIBLE: float = 0.1
const SCORCH_RUBBLE: float = 0.85
const SCORCH_STEPS: int = 10

# Grido di chi vede il fuoco per primo: lo imposta GameScene (stesso schema di PitDriveService.shout_sound_emitter).
static var alarm_sound_emitter: Callable = Callable()

static var _next_pending_check: float = -INF
# Incendi della banda (2026-12-06, richiesta utente: la gente torna e vede il fumo, ma non accorre con la banda ancora
# lì): id dell'edificio -> id della banda. Finché la banda è sulla mappa nessuno scopre quel fuoco; appena è uscita
# l'allarme lo dà il più vicino sveglio, a qualsiasi distanza e livello. Solo in memoria: dopo un caricamento a banda
# ancora in fuga, quel fuoco si scopre con le regole normali.
static var _seen_at_ignition: Dictionary = {}


static func tick(ctx: GameContext, now: float, effects: GameEffects) -> void:
	if ctx.world == null or ctx.game_data == null:
		return
	FireStateService.note_burning(ctx.world, now)
	if ctx.game_data.building_fire_pending and now >= _next_pending_check:
		_next_pending_check = now + PENDING_CHECK_INTERVAL_DAYS
		var building := FireRiskIndex.pick_lit_building(ctx.world, ctx.game_data, now)
		if building != null:
			ctx.game_data.building_fire_pending = false
			ignite(ctx, building, now, effects, "evento casuale")
	for building in ctx.world.buildings.duplicate():
		if building.fire_level > 0.0 and not building.is_demolished:
			_advance(ctx, building, now, effects)
			if building.fire_level > 0.0 and not building.fire_discovered:
				_check_discovery(ctx, building, effects)
		elif building.fire_scorch > 0.0 or building.fire_scorch_drawn_step > 0:
			_refresh_scorch(building, effects)


# Fase del fuoco: 0 principio, 1 pieno, 2 devastante; -1 spento.
static func phase_of(level: float) -> int:
	if level <= 0.0:
		return -1
	for i in range(PHASE_LIMITS.size()):
		if level < PHASE_LIMITS[i]:
			return i
	return PHASE_LIMITS.size() - 1


# Accende un incendio nell'edificio. false se non può bruciare (demolito, cantiere, macerie, già in fiamme).
# `band_party_id` (2026-12-06): acceso dalla banda, scoperto a razzia finita (_seen_at_ignition, _party_raiding); -1 = incendio normale.
static func ignite(ctx: GameContext, building: Building, now: float, effects: GameEffects, reason: String,
		band_party_id: int = -1) -> bool:
	if building == null or building.is_demolished or not building.is_complete or building.is_rubble() or building.fire_level > 0.0:
		return false
	building.fire_level = START_LEVEL
	building.fire_max_level = START_LEVEL
	building.fire_last_update = now
	building.fire_discovered = false
	building.fire_injured = 0
	if band_party_id >= 0:
		_seen_at_ignition[building.id] = band_party_id
	DebugLogging.print_fire("[FIRE] %s #%d prende fuoco (%s): brucerà tutto in %.1f giorni se nessuno lo spegne." % [
		building.get_display_name(), building.id, reason, _burn_days(building)])
	# Storia della partita (M8). Senza contesto (banda che incendia andandosene, BandRaidService.burn_on_leave): la storia
	# non annota gli incendi della banda, quindi game_data non serve.
	ChronicleService.on_building_fire(ctx.game_data if ctx != null else null, building, band_party_id)
	effects.refresh_building_cell(building)
	return true


static func _advance(ctx: GameContext, building: Building, now: float, effects: GameEffects) -> void:
	# Dopo un caricamento il momento dell'ultimo giro non è salvato: si riparte da adesso.
	if building.fire_last_update < 0.0:
		building.fire_last_update = now
		return
	var elapsed := now - building.fire_last_update
	if elapsed <= 0.0:
		return
	var previous_update := building.fire_last_update
	building.fire_last_update = now
	var old_level := building.fire_level
	var old_max := building.fire_max_level
	var level := advance_level(old_level, elapsed, _burn_days(building))
	# Terra e rami (passo 2b): chi è al posto toglie livelli secondo la fase in cui era il fuoco; acqua (passo 3): i getti
	# di questo giro.
	var beaters := 0
	if building.fire_discovered:
		var fighting := FirefightingService.update_fighters(ctx, building, now)
		beaters = int(fighting["beaters"])
		level -= float(beaters) * FirefightingService.earth_levels_per_day(building, phase_of(old_level)) * elapsed
		level -= float(fighting["water_levels"])
	if level <= 0.0:
		_extinguish(ctx, building, effects, beaters)
		return
	building.fire_level = level
	building.fire_max_level = maxf(old_max, level)
	# Ustioni (passo 2c): chi batte le fiamme a ogni tiro di BURN_ROLL_INTERVAL_DAYS, chi è dentro al cambio di fase.
	var rolls := floori(now / FirefightingService.BURN_ROLL_INTERVAL_DAYS) - floori(previous_update / FirefightingService.BURN_ROLL_INTERVAL_DAYS)
	building.fire_injured += FirefightingService.roll_burns(ctx, building, phase_of(old_level), phase_of(level), rolls, effects)
	if phase_of(level) == PHASE_LIMITS.size() - 1:
		var hours := floori(now * HOURS_PER_DAY) - floori(previous_update * HOURS_PER_DAY)
		if hours > 0:
			_try_spread(ctx, building, hours, now, effects)
	# Danno = livello più alto raggiunto (un fuoco battuto e poi ripreso non rovina due volte la stessa parte).
	var max_durability := building.rules.max_durability if building.rules != null else 0
	if max_durability > 0:
		var burned_durability := minf((building.fire_max_level - old_max) / MAX_LEVEL * float(max_durability), building.current_durability)
		building.current_durability -= burned_durability
		building.fire_scorch = minf(building.fire_scorch + burned_durability, float(max_durability))
	if building.fire_level >= MAX_LEVEL or (max_durability > 0 and building.current_durability <= 0.0):
		_burn_down(ctx, building, effects)
		return
	if floori(old_level / REDRAW_STEP) != floori(building.fire_level / REDRAW_STEP):
		if phase_of(old_level) != phase_of(building.fire_level):
			DebugLogging.print_fire("[FIRE] %s #%d: fuoco a %.0f (fase %d), Integrità %.0f, %d persone battono le fiamme." % [
				building.get_display_name(), building.id, building.fire_level, phase_of(building.fire_level), building.current_durability, beaters])
		effects.refresh_building_cell(building)


# Qualcuno si accorge del fuoco? Il più vicino (chi è dentro sta a distanza 0) grida l'allarme.
static func _check_discovery(ctx: GameContext, building: Building, effects: GameEffects) -> void:
	var seen := _seen_at_ignition.has(building.id)
	if seen and _party_raiding(ctx.game_data, int(_seen_at_ignition[building.id])):
		return
	if building.fire_level < NOTICE_LEVEL_AWAKE and not seen:
		return
	var radius: float = INF if seen else DISCOVERY_RADIUS[phase_of(building.fire_level)]
	var shouter: HumanIndividual = null
	var best := INF
	for member in ctx.individuals:
		# Il rapito portato via dalla banda non dà l'allarme (2026-12-08, richiesta utente).
		if member == null or ctx.age_band_of(member) == HumanTypes.AgeBand.INFANT or member.is_captive():
			continue
		var distance := distance_to_building(member, building)
		var asleep := _is_asleep(member)
		if distance > 0.0 and (distance > radius or asleep):
			continue
		if asleep and building.fire_level < NOTICE_LEVEL_ASLEEP:
			continue
		if distance < best:
			best = distance
			shouter = member
	if shouter == null:
		return
	_seen_at_ignition.erase(building.id)
	DebugLogging.print_fire("[FIRE] %s #%d: %s #%d vede il fuoco (a %.1f microcelle, fase %d) e dà l'allarme." % [
		building.get_display_name(), building.id, shouter.name, shouter.id, best, phase_of(building.fire_level)])
	effects.notify(NotificationTypes.NotificationPopupType.BUILDING_FIRE,
		GameContext.tr_text("notification_building_fire").format({"name": shouter.name, "building": building.get_display_name()}),
		false, NotificationTypes.target_building(building))
	if alarm_sound_emitter.is_valid():
		alarm_sound_emitter.call(shouter)
	_raise_alarm(ctx, building, effects, shouter)


# Razzia ancora in corso (2026-12-07, richiesta utente: il fuoco della banda si scopre a razzia finita, non quando la banda
# esce dalla mappa — le capanne crollavano prima). Chi accorre rispetta la distanza dalla banda che se ne va
# (BandRaidService.keep_clear).
static func _party_raiding(game_data: GameData, party_id: int) -> bool:
	for party in game_data.visitor_parties:
		if party.id == party_id:
			return party.phase == VisitorTypes.Phase.RAIDING
	return false


# Allarme dato (scoperta o propagazione): accorrono gli adulti, scappano bambini e ragazzi vicini e gli animali tenuti
# nell'edificio tornano selvatici. `shouter` (chi ha visto il fuoco, null nella propagazione) accorre da qualsiasi distanza.
static func _raise_alarm(ctx: GameContext, building: Building, effects: GameEffects, shouter: HumanIndividual = null) -> void:
	building.fire_discovered = true
	var started := FirefightingService.call_firefighters(ctx, building, shouter)
	var fled := FirefightingService.send_children_away(ctx, building)
	var animals := DomesticAnimalLifeService.flee_from_fire(ctx, building, effects)
	DebugLogging.print_fire("[FIRE] %s #%d: accorrono in %d, scappano %d bambini e ragazzi e %d animali." % [
		building.get_display_name(), building.id, started, fled, animals])


# Fase devastante: il fuoco passa ai vicini entro SPREAD_DISTANCE, SPREAD_CHANCE_PER_HOUR per ogni ora passata.
static func _try_spread(ctx: GameContext, building: Building, hours: int, now: float, effects: GameEffects) -> void:
	var source_rect := world_rect(building)
	var chance := 1.0 - pow(1.0 - SPREAD_CHANCE_PER_HOUR, float(hours))
	for neighbor in ctx.world.buildings.duplicate():
		if neighbor == building or neighbor.rules == null or neighbor.rules.non_flammable:
			continue
		if neighbor.is_demolished or not neighbor.is_complete or neighbor.is_rubble() or neighbor.fire_level > 0.0:
			continue
		if rect_distance(source_rect, world_rect(neighbor)) > SPREAD_DISTANCE:
			continue
		if randf() >= chance:
			continue
		if not ignite(ctx, neighbor, now, effects, "propagazione da %s #%d" % [building.get_display_name(), building.id]):
			continue
		effects.notify(NotificationTypes.NotificationPopupType.BUILDING_FIRE,
			GameContext.tr_text("notification_building_fire_spread").format({"building": neighbor.get_display_name(),
				"source": building.get_display_name()}), false, NotificationTypes.target_building(neighbor))
		_raise_alarm(ctx, neighbor, effects)


# Quanto è annerito `building` da disegnare (0..1): in proporzione all'Integrità bruciata non riparata, le macerie del
# fuoco sempre scure.
static func scorch_ratio(building: Building) -> float:
	if building == null:
		return 0.0
	if building.is_rubble():
		return SCORCH_RUBBLE if building.rubble_origin == Building.RUBBLE_ORIGIN_FIRE else 0.0
	var max_durability := building.rules.max_durability if building.rules != null else 0
	if building.fire_scorch <= 0.0 or max_durability <= 0:
		return 0.0
	var ratio := building.fire_scorch / float(max_durability) / SCORCH_FULL_RATIO
	return clampf(maxf(ratio, SCORCH_MIN_VISIBLE), 0.0, 1.0)


# Ridisegna la cella quando l'annerito cambia gradino (la riparazione lo fa calare a poco a poco).
static func _refresh_scorch(building: Building, effects: GameEffects) -> void:
	var step := ceili(scorch_ratio(building) * float(SCORCH_STEPS))
	if step == building.fire_scorch_drawn_step:
		return
	var first := building.fire_scorch_drawn_step < 0
	building.fire_scorch_drawn_step = step
	if not first:
		effects.refresh_building_cell(building)


# Rettangolo dell'edificio in microcelle del mondo (macrocella × WIDTH + microcella).
static func world_rect(building: Building) -> Rect2:
	var origin := Vector2(building.macro_x * World.WIDTH + building.micro_x, building.macro_y * World.HEIGHT + building.micro_y)
	return Rect2(origin, Vector2(BuildingFootprint.size_of(building)))


static func rect_distance(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return sqrt(dx * dx + dy * dy)


# Fuoco spento (passo 2b): brucia la quota del livello più alto raggiunto di ciò che c'è dentro, tutti tornano al lavoro,
# notifica dell'esito. L'Integrità persa resta: la riparazione riparte da sola ora che il fuoco è spento.
static func _extinguish(ctx: GameContext, building: Building, effects: GameEffects, beaters: int) -> void:
	var burned := clampf(building.fire_max_level / MAX_LEVEL, 0.0, 1.0)
	burn_contents(building, burned)
	building.fire_level = 0.0
	building.fire_discovered = false
	FirefightingService.end_firefighting(ctx, building.id)
	var max_durability := building.rules.max_durability if building.rules != null else 0
	var durability_percent := roundi(building.current_durability / float(max_durability) * 100.0) if max_durability > 0 else 100
	DebugLogging.print_fire("[FIRE] %s #%d spento da %d persone (fuoco arrivato a %.0f): Integrità %d%%, perso il %d%% di ciò che c'era dentro, %d ustionati." % [
		building.get_display_name(), building.id, beaters, building.fire_max_level, durability_percent, roundi(burned * 100.0), building.fire_injured])
	var text := GameContext.tr_text("notification_building_fire_out").format({"building": building.get_display_name(),
		"durability": durability_percent, "lost": roundi(burned * 100.0)})
	if building.fire_injured > 0:
		text += GameContext.tr_text("notification_building_fire_injured").format({"injured": building.fire_injured})
	effects.notify(NotificationTypes.NotificationPopupType.BUILDING_FIRE_OUTCOME, text, false, NotificationTypes.target_building(building))
	# Riparazione della parte bruciata subito, anche sopra la soglia automatica (passo 5, decisione utente).
	if RepairAction.is_building_repairable(building) and building.current_durability < float(max_durability):
		building.repair_requested = true
	effects.refresh_building_cell(building)


# Rettangolo dell'edificio nel riferimento di `member` (microcelle della sua macrocella HOME).
static func rect_for(member: HumanIndividual, building: Building) -> Rect2:
	var anchor := Vector2(building.micro_x, building.micro_y) + TaskBuilderService.macro_offset(member, Vector2i(building.macro_x, building.macro_y))
	return Rect2(anchor, Vector2(BuildingFootprint.size_of(building)))


# Distanza di `member` dal bordo dell'edificio; 0 = dentro.
static func distance_to_building(member: HumanIndividual, building: Building) -> float:
	return _distance_to_rect(member.position, rect_for(member, building))


static func _distance_to_rect(point: Vector2, rect: Rect2) -> float:
	var closest := Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))
	return point.distance_to(closest)


static func _is_asleep(member: HumanIndividual) -> bool:
	return member.current_task != null and member.current_task.get_current_action() is RestAction


# Livello dopo `elapsed` giorni a partire da `level`, con il tempo totale `burn_days` diviso tra le fasi.
static func advance_level(level: float, elapsed: float, burn_days: float) -> float:
	var remaining := elapsed
	var lower := 0.0
	for i in range(PHASE_LIMITS.size()):
		var limit: float = PHASE_LIMITS[i]
		if level < limit and remaining > 0.0:
			var rate := (limit - lower) / (PHASE_TIME_SHARES[i] * burn_days)
			var time_to_limit := (limit - level) / rate
			if remaining >= time_to_limit:
				level = limit
				remaining -= time_to_limit
			else:
				level += rate * remaining
				remaining = 0.0
		lower = limit
	return minf(level, MAX_LEVEL)


# Crescita del fuoco nella fase `phase` di `building`, in livelli al giorno.
static func phase_growth_per_day(building: Building, phase: int) -> float:
	if phase < 0 or phase >= PHASE_LIMITS.size():
		return 0.0
	var lower: float = PHASE_LIMITS[phase - 1] if phase > 0 else 0.0
	return (PHASE_LIMITS[phase] - lower) / (PHASE_TIME_SHARES[phase] * _burn_days(building))


static func _burn_days(building: Building) -> float:
	return maxf(building.rules.fire_burn_days if building.rules != null else 3.0, 0.01)


static func _burn_down(ctx: GameContext, building: Building, effects: GameEffects) -> void:
	var burned := clampf(building.fire_max_level / MAX_LEVEL, 0.0, 1.0)
	burn_contents(building, burned)
	DebugLogging.print_fire("[FIRE] %s #%d bruciato fino al crollo (fuoco a %.0f): perso il %d%% di ciò che c'era dentro." % [
		building.get_display_name(), building.id, building.fire_max_level, roundi(burned * 100.0)])
	building.fire_level = 0.0
	building.fire_discovered = false
	FirefightingService.end_firefighting(ctx, building.id)
	# Crollato senza che nessuno desse l'allarme: gli animali ancora dentro scappano ora.
	DomesticAnimalLifeService.flee_from_fire(ctx, building, effects)
	DebugLogging.print_fire("[FIRE] %s #%d: %d ustionati." % [building.get_display_name(), building.id, building.fire_injured])
	BuildingLifecycleService.collapse(ctx, building, effects, true, Building.RUBBLE_ORIGIN_FIRE)


# Brucia la quota `fraction` (0..1) di magazzino, prodotti finiti e Attrezzeria: di ogni voce resta la parte intera per
# difetto del resto; dei pezzi usati restano i primi.
static func burn_contents(building: Building, fraction: float) -> void:
	var keep := 1.0 - clampf(fraction, 0.0, 1.0)
	for store in [building.stored_resources, building.toolkit]:
		for resource_name in (store as Dictionary).keys():
			var entry: Dictionary = store[resource_name]
			var kept := floori(float(int(entry.get("quantity", 0))) * keep)
			if kept <= 0:
				store.erase(resource_name)
				continue
			entry["quantity"] = kept
			var used := ToolInstance.get_used_instances(entry)
			if used.size() > kept:
				used = used.slice(0, kept)
				ToolInstance.set_used_instances(entry, used)
	for output_name in building.production_output.keys():
		var kept_output := floori(float(int(building.production_output[output_name])) * keep)
		if kept_output <= 0:
			building.production_output.erase(output_name)
		else:
			building.production_output[output_name] = kept_output
