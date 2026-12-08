class_name FogOfWarRenderer
extends Node2D

# Step 3 (con fix) della fog of war: decadimento MULTI-LIVELLO (tre tier, velocità diverse)
# oltre alla persistenza (FogOfWarMemory) e al calcolo geometrico per-frame — ancora NESSUN
# modificatore esterno da tech/gossip (diverso dal piano "Step 4" del 2026-09-02 sotto, che è
# multi-sorgente umana, non modificatori — i modificatori tech restano scope futuro non iniziato).
# Cinque gradazioni di overlay:
#   - dentro visibility_radius ORA -> nessun overlay, stato "live" (e mark_seen aggiornato)
#   - FUORI dal raggio ma is_detail_fresh -> overlay minimo (recent_overlay_alpha): "ricordo
#     recente, non più osservato in tempo reale" — distinto dal live, non confuso con esso
#   - detail scaduto, is_resource_fresh ancora vero -> overlay leggero (dettaglio/entità in
#     movimento, es. animali, dimenticato per primo — decade più in fretta)
#   - anche resource scaduto, is_terrain_fresh ancora vero -> overlay medio (stesso valore del
#     "congelato" dello Step 2 — risorse/occupazione a grana media, velocità intermedia)
#   - anche terrain scaduto -> nero pieno (il tipo di cella/terreno è l'ultimo a essere
#     dimenticato, decade più lentamente)
#
# FIX rispetto alla prima versione dello Step 3: "dentro il raggio" ORA è un controllo esplicito
# PRIMA della catena sui tier, non più dedotto implicitamente dal fatto che is_detail_fresh sia
# sempre vera lì (con detail_memory_days alzato da 1 a 10, quel presupposto rendeva "sto
# guardando la cella adesso" e "l'ho vista negli ultimi 10 giorni ma non sono più lì"
# visivamente indistinguibili — entrambi "nessun overlay" per un'intera settimana e mezza).
# is_detail_fresh su FogOfWarMemory resta invariata (query pura): il fix è solo qui, in COME
# FogOfWarRenderer sceglie il colore.
#
# Il decadimento è calcolato PIGRAMENTE ad ogni _draw() (i tre getter di FogOfWarMemory), non
# ticchettato nel tempo: nessun processo periodico che aggiorna o rimuove entry scadute — vedi
# FogOfWarMemory.gd per il perché le entry scadute restano comunque nel dizionario, solo ignorate.
#
# Animali (AnimalGroupRenderer): visibili SOLO nei primi due stati — in raggio (trasparente) o
# dettaglio ancora fresco (recent_overlay_alpha). Sotto overlay leggero/medio/nero non si
# disegnano: vedi is_animal_visible_at, interrogata per ogni istanza a ogni frame.
#
# Nodo separato da MicroCellRenderer (non baked nel suo _draw()) apposta: quel _draw() ridisegna
# anche il terreno (loop su tutte le 10.000 microcelle) e va richiamato solo sui cambi di stato
# reali del mondo. La fog invece deve aggiornarsi ad ogni frame in cui una sorgente rilevante si
# muove — tenerla qui evita di forzare un redraw dell'intera griglia terreno/vegetazione solo
# perché qualcuno ha fatto un passo. Deve essere l'ULTIMO figlio aggiunto in GameScene (l'ordine
# dei figli è l'ordine di disegno in Godot 2D): sopra renderer/animali/HumanIndividualView, così
# l'overlay copre davvero tutto quello che nasconde.
#
# raggio come campo di QUESTO nodo, non di HumanIndividual: la percezione è un concetto di
# rendering/gameplay (in futuro dipenderà da tech/edifici/modificatori esterni), HumanIndividual
# resta puro stato di posizione/movimento/selezione — stesso principio già applicato per
# HumanIndividualView/HumanIndividualController. Questo renderer (Step 4, 2026-09-02) non tiene
# nemmeno più un riferimento a HumanIndividual — vedi source_positions sotto: riceve solo posizioni
# già risolte, l'identità di chi le genera è affare di GameScene.
#
# FogOfWarMemory è posseduta da GameScene (non da questo renderer) e passata qui via setup() —
# vedi FogOfWarMemory.gd per il perché (un futuro step di persistenza su save dovrà passarla a
# GameSaveService/GameLoadService come già fa con game_data/world, mai scavando nello stato
# interno di un renderer).

const CELL_SIZE: int = 10 # stesso fattore pixel/microcella di MicroCellRenderer/HumanIndividualView

# Nero pieno: tier terreno scaduto (o mai vista) — puro sconosciuto/non tracciato.
const OVERLAY_COLOR := Color(0, 0, 0, 1.0)
# Semi-trasparente scurito medio: tier risorse scaduto ma terreno ancora fresco — stesso valore
# del "congelato" dello Step 2, ora un gradino intermedio invece dello stato finale.
const FROZEN_OVERLAY_COLOR := Color(0, 0, 0, 0.5)
# Overlay leggero: solo il tier dettaglio (entità in movimento) è scaduto, risorse e terreno
# ancora freschi — il gradino più vicino alla piena visibilità.
const LIGHT_OVERLAY_COLOR := Color(0, 0, 0, 0.25)

# Trasparente ESPLICITO (Step 3.1, texture persistente) — a differenza del vecchio draw_rect() mai
# chiamato per le celle in raggio (trasparenza implicita quel frame, nessun comando emesso), la
# texture persistente mantiene l'ultimo valore scritto in un pixel finché qualcosa non lo
# sovrascrive di nuovo: una cella che entra in raggio deve ricevere ESPLICITAMENTE questo colore,
# altrimenti si porterebbe dietro il colore/alpha del giro precedente.
const TRANSPARENT_COLOR := Color(0, 0, 0, 0)

# Macchie verde-grigio sfocate disegnate SOPRA FROZEN_OVERLAY_COLOR (vedi _draw_stale_vegetation_
# hint) — non un colore di FogOfWarRules (quella risorsa resta per le sole soglie in giorni, non
# per costanti di rendering: stessa distinzione già valida per OVERLAY_COLOR/FROZEN_OVERLAY_COLOR/
# LIGHT_OVERLAY_COLOR sopra, mai spostate lì).
const STALE_VEGETATION_BLOB_COLOR := Color(0.28, 0.34, 0.2, 0.8)

@export var visibility_radius: float = 6.0 # microcelle
# Overlay minimo per lo stato "ricordo recente ma non più in vista ora" (fuori dal raggio, ma
# ancora entro detail_memory_days) — @export separato (non un const come gli altri tre colori
# sopra) perché è il valore più speculativo, il più probabile da ritarare a vista una volta
# provato in editor.
@export var recent_overlay_alpha: float = 0.1

# Tre soglie di decadimento — non più hardcoded qui: lette da FogOfWarRules (.tres) tramite
# FogOfWarCalculator dentro setup() sotto, con questi stessi valori come fallback se la risorsa
# manca. Campi di ISTANZA semplici (non @export: nessuna istanza di questo nodo viene mai creata
# da una scena con override nell'editor, sempre .new() da GameScene._activate_live_cell, quindi
# un @export qui non avrebbe mai avuto effetto reale) per lo stesso motivo di visibility_radius
# sopra: sono soglie di percezione/gameplay (in futuro modificabili da tech/edifici, Step 4), la
# memoria (FogOfWarMemory) resta agnostica sul perché di questi numeri. Ordine crescente per
# design (detail < resource < terrain — il tipo di terreno si dimentica più lentamente delle
# risorse, che a loro volta durano più delle posizioni esatte/entità in movimento): non imposto
# qui via codice, responsabilità di chi tara FogOfWarRules.
var detail_memory_days: int = 10
var resource_memory_days: int = 30
var terrain_memory_days: int = 90

# Versione dell'insieme "visibile in dettaglio" (2026-09-20, richiesta utente — evitare il refresh
# vegetazione da movimento quando non e' comparsa nessuna cella nuova, vedi GameScene._process/
# _refresh_resource_visuals). L'insieme calcolato da compute_visible_positions e' (in raggio) U
# (risorse ancora fresche in memoria): cresce SOLO quando una cella entra in raggio senza essere gia' fresca
# (vedi _mark_seen_and_invalidate) e cala SOLO quando cambia il giorno (le entry scadono, vedi
# update_visibility) — questo contatore sale in ENTRAMBI i casi, mai altrove. Dal 2026-10-24 (progetto B fase 3) al
# cambio di giorno sale una volta per ogni cella davvero uscita (_log_memory_exits), non più sempre. Un chiamante che memorizza il
# valore letto al momento del suo ultimo calcolo sa che, se e' ancora lo stesso, il risultato di
# compute_visible_positions e' identico. Assume resource_memory_days/visibility_radius costanti tra due
# letture: i giorni cambiano solo con refresh_memory_days, che alza anche questa versione.
var visible_set_version: int = 0

# ELENCO DELLE MICROCELLE ENTRATE IN VISTA E USCITE (2026-10-04, richiesta utente — disponibilità di bastoni/sassi/
# uova/lotti d'erba aggiornate per aggiunta nei ridisegni per movimento, vedi GameScene._refresh_resource_visuals). Ogni
# volta che visible_set_version sale perché una microcella entra nell'insieme visibile (_mark_seen_and_invalidate) o, dal
# 2026-10-24 (progetto B fase 3), ne esce perché la sua memoria è scaduta al cambio di giorno (_log_memory_exits), si
# aggiunge qui Vector3i(x, y, 1 entrata / 0 uscita): tra due letture, i cambiamenti sono la coda dell'elenco. Gli altri
# cambiamenti dell'insieme (pavimento delle zone di lavoro; visibilità degli edifici; cella senza memoria; giorno andato
# indietro o salto di molti giorni; elenco troppo lungo) azzerano l'elenco e alzano `_newly_visible_epoch`: chi aveva
# letto prima riceve null e ricalcola tutto.
# Invariante: visible_set_version == _newly_visible_base_version + _newly_visible_log.size() nella stessa epoca.
var _newly_visible_log: Array = []
var _newly_visible_base_version: int = 0
var _newly_visible_epoch: int = 0
const VISIBLE_CHANGE_ENTERED := 1
const VISIBLE_CHANGE_EXITED := 0
# Oltre questa lunghezza l'elenco si azzera (un ricalcolo completo per chi legge), così non cresce senza fine.
const VISIBLE_CHANGE_LOG_MAX := 20000
# Salto di giorni oltre il quale non si cercano le uscite giorno per giorno (caricamento, debug): azzeramento.
const MEMORY_EXIT_MAX_DAY_GAP := 60


func get_newly_visible_epoch() -> int:
	return _newly_visible_epoch


# true se il renderer ha già ricevuto il giorno `absolute_day` (update_visibility): solo allora l'elenco dei cambiamenti
# contiene anche le uscite di quel giorno.
func is_visibility_day_current(absolute_day: int) -> bool:
	return absolute_day == _current_absolute_day


# Cambiamenti dell'insieme visibile dopo `version` letta nell'epoca `epoch`, al netto (una cella entrata e poi uscita conta
# solo come uscita, e viceversa): {"entered": Array[Vector2i], "exited": Array[Vector2i]}. null se l'elenco non può
# dirlo (epoca diversa, versione fuori dall'elenco): il chiamante ricalcola tutto.
func get_visible_changes_since(epoch: int, version: int) -> Variant:
	if epoch != _newly_visible_epoch:
		return null
	if version < _newly_visible_base_version or version > visible_set_version:
		return null
	var start: int = version - _newly_visible_base_version
	if start > _newly_visible_log.size():
		return null
	var last_kind: Dictionary = {}
	for i in range(start, _newly_visible_log.size()):
		var change: Vector3i = _newly_visible_log[i]
		last_kind[Vector2i(change.x, change.y)] = change.z
	var entered: Array = []
	var exited: Array = []
	for pos in last_kind:
		if last_kind[pos] == VISIBLE_CHANGE_ENTERED:
			entered.append(pos)
		else:
			exited.append(pos)
	return {"entered": entered, "exited": exited}


func _reset_newly_visible_log() -> void:
	_newly_visible_epoch += 1
	_newly_visible_log.clear()
	_newly_visible_base_version = visible_set_version


func _log_visible_change(pos: Vector2i, kind: int) -> void:
	visible_set_version += 1
	if _newly_visible_log.size() >= VISIBLE_CHANGE_LOG_MAX:
		_reset_newly_visible_log()
		return
	_newly_visible_log.append(Vector3i(pos.x, pos.y, kind))


# Uscite per scadenza della memoria al passaggio dal giorno `previous_day` a `current_day` (2026-10-24, progetto B fase
# 3): escono le celle viste per l'ultima volta tra previous_day - resource_memory_days e current_day - resource_memory_days
# - 1 (fresche ieri, scadute oggi), tranne il pavimento delle zone di lavoro e quelle in raggio. Da chiamare DOPO il
# mark_seen delle celle in raggio, che le porta al giorno corrente.
func _log_memory_exits(previous_day: int, current_day: int) -> void:
	var floor_positions: Dictionary = fog_of_war_memory.floor_positions
	for last_day in range(previous_day - resource_memory_days, current_day - resource_memory_days):
		for pos in fog_of_war_memory.positions_last_seen_on(last_day):
			if floor_positions.has(pos) or _source_visible_positions.has(pos) or _building_visible_positions.has(pos):
				continue
			if pos.x < 0 or pos.y < 0 or pos.x >= World.WIDTH or pos.y >= World.HEIGHT:
				continue
			_log_visible_change(pos, VISIBLE_CHANGE_EXITED)

# Posizioni (Vector2, LOCALI a questo renderer — cioè già nello spazio di QUESTA macrocella, non
# quello di partenza dell'individuo) di TUTTE le sorgenti di visibilità rilevanti per questa cella
# — Step 4 FoW multi-sorgente, 2026-09-02: SOSTITUISCE il vecchio singolo campo `individual`
# (HumanIndividual). Deliberatamente Array[Vector2], non Array[HumanIndividual]: un individuo
# fisicamente in una cella DIVERSA da questa contribuisce comunque alla visibilità di QUESTA cella
# (se abbastanza vicino, vedi GameScene._relevant_source_positions_for_cell), ma la sua posizione va
# TRADOTTA nello spazio locale di QUESTA cella prima di arrivare qui — mai mutare
# HumanIndividual.position stessa per farlo (romperebbe ogni altro consumatore, che si aspetta
# sempre la posizione vera locale a home_macro_coords). Questo renderer resta quindi agnostico su
# "chi" genera visibilità, sa solo "dove" — nessuna dipendenza da HumanIndividual qui dentro.
# Aggiornato ogni frame da GameScene tramite update_visibility() sotto (mai da questo file).
var source_positions: Array[Vector2] = []
var fog_of_war_memory: FogOfWarMemory

# Vector2i -> true, per le microcelle con almeno un individuo TREE/SHRUB/GRASS — vedi
# set_vegetation_presence/_draw_stale_vegetation_hint. Aggiornato da GameScene ogni volta che
# rigenera la vegetazione (attivazione cella o checkpoint stagionale) — sì, quindi con lo stesso
# ritardo di tutto il resto della vegetazione, ma qui va bene: serve solo "c'è più o meno
# vegetazione qui", non l'identità precisa di un singolo individuo, e le posizioni sono comunque
# stabili da un checkpoint all'altro (vedi ResourcePositionService, prefix-stabile). A differenza
# di "questo individuo preciso è ancora quello che ricordo", che dipende dal movimento del player
# minuto per minuto — per questo quella domanda NON vive più in MicroCellRenderer (vedi la
# discussione che ha portato a spostare l'Opzione B qui): qui il decadimento resta guidato dallo
# stesso ciclo per-frame di tutto il resto di questo renderer, mai dal rebuild a checkpoint.
#
# GRASS incluso (2026-09-04, prima escluso apposta): l'hint sintetico serve solo "c'è più o meno
# vegetazione qui", non l'identità di un individuo — esattamente il livello di dettaglio che GRASS
# offre già di suo (un lotto = un'unica entità senza identità individuale, vedi
# VegetationPositionService), quindi non c'era una ragione reale per escluderla da questo segnale
# grossolano, solo l'assenza di identità individuale che qui non serve comunque.
var _vegetation_presence: Dictionary = {}

# Vector2i -> true: microcelle entro rules.visibility_radius di un edificio presente in QUESTA
# macrocella (vedi GameScene._building_visible_positions_for_cell) — trattate esattamente come il
# raggio del player (vedi in_radius sotto): nessun overlay, mark_seen aggiornato ogni volta che
# questo renderer ridisegna. Permanente finché l'edificio esiste (World.buildings resta la fonte
# di verità, questo set è solo una cache di sessione ricalcolata da GameScene ad ogni cambio),
# indipendente dalla posizione del player — è esattamente ciò che permette a un edificio lontano
# di restare "conosciuto" anche quando il player è altrove, e impedisce a FogOfWarMemory di
# svuotarsi del tutto e far scattare IndividualVegetationService.forget_known_individuals per una
# macrocella che in realtà è ancora viva (vedi GameScene._forget_vegetation_identity).
var _building_visible_positions: Dictionary = {}

# Vector2i -> true: microcelle "visibili ORA via una qualunque sorgente" — cache dello "splat"
# (misurato 2026-09-02, richiesta utente: 25-30ms/redraw con 5 sorgenti, quasi ogni frame durante
# il movimento, sopra budget frame a 60/30fps). PRIMA il ciclo da 10.000 celle testava ogni cella
# contro le N sorgenti (O(10.000×N)); ORA, per ciascuna sorgente, si marcano solo le ~113 microcelle
# nel suo raggio (bounding box ± visibility_radius, poi distance check) — O(N×113) invece di
# O(10.000×N) — PRIMA del ciclo principale, che poi fa un lookup O(1) su questo dizionario invece
# del test a N vie per cella. Ricalcolata SOLO quando source_positions cambia davvero (vedi
# update_visibility() sotto — non ha senso rifare lo splat se nessuna sorgente si è mossa),
# _building_visible_positions sopra resta un dizionario a parte (già O(1), non dipende dalle
# sorgenti, nessun motivo di fonderli).
var _source_visible_positions: Dictionary = {}
# Cerchi per persona, aggiornati a pezzi (2026-12-06, scatti 3D: gs_nebbia 4-6 ms per fotogramma col villaggio in movimento).
# Vector2i -> int: quante sorgenti vedono la microcella (le chiavi sono esattamente _source_visible_positions).
# _source_discs[i]: le microcelle del cerchio della sorgente i (stesso ordine di source_positions). Quando una sola
# persona cambia microcella si toglie il suo vecchio cerchio e si aggiunge il nuovo: le celle che passano da 0 a 1 sono
# "entrate", da 1 a 0 "uscite" — niente più cerchi di tutti, mark_seen di tutte le celle e confronto sull'insieme intero.
var _source_cell_counts: Dictionary = {}
var _source_discs: Array = []

# Vector2i -> true: microcelle in cui gli animali si disegnano — in raggio ORA o dettaglio ancora
# fresco (is_detail_fresh), cioè i due stati con velo trasparente o recent_overlay_alpha (vedi
# _flush_position: stessa soglia detail_memory_days, così velo e animali non possono dissentire).
# Cache sorella di quella dietro visible_set_version/compute_visible_positions (che usa invece la
# soglia risorse), invalidata negli stessi punti:
#   - una cella che entra in raggio viene aggiunta SUBITO (_mark_seen_and_invalidate: appena vista,
#     è per definizione dettaglio fresco) — nessuna ricostruzione durante il movimento;
#   - cambio giorno: le entry possono scadere -> ricostruzione pigra alla prima interrogazione
#     (_rebuild_animal_visible_positions, una scansione di last_seen_by_position al giorno);
#   - senza FogOfWarMemory (difensivo) l'insieme è il solo raggio -> invalidata a ogni spostamento.
# Una cella che ESCE dal raggio resta dettaglio fresco (vista oggi), quindi non va tolta.
# FogOfWarMemory.prune_stale rimuove solo entry oltre il tier più lungo, mai dettaglio fresco.
var _animal_visible_positions: Dictionary = {}
var _animal_visible_cache_valid: bool = false

# Vector2i -> Color: cache del tier/colore per le celle FUORI dal raggio splat (misurato
# 2026-09-02, richiesta utente: dentro "decisione" i lookup su FogOfWarMemory —
# is_detail_fresh/is_resource_fresh/is_terrain_fresh, fino a 3 per cella — dominavano davvero,
# 16-20ms su 21-25ms). Una cella fuori raggio ha un tier che dipende SOLO da (last_seen_by_
# position.get(pos), giorno corrente) — se nessuna delle due è cambiata dall'ultimo calcolo per
# quella cella, il risultato cacheato resta valido per costruzione, niente altro nel codice tocca
# last_seen_by_position al di fuori dei quattro punti che invalidano (vedi _mark_seen_and_
# invalidate/mark_positions_dirty). Popolamento PIGRO (mai precalcolata per l'intera griglia):
# _flush_position la consulta, e se assente calcola come prima e la scrive lì per il prossimo
# giro. Le celle IN_RADIUS non la consultano mai (il loro esito, "live", non passa mai da qui).
#
# AGGIORNAMENTO Step 3.4 (2026-09-03): valore ridotto da {"color": Color, "show_hint": bool} al
# solo Color — show_hint non è più una proprietà cacheata insieme al colore (vedi
# _frozen_tier_positions sotto per il perché: dipendeva da _vegetation_presence, che cambia a un
# ritmo diverso dal colore, quindi tenerli insieme costringeva a invalidare l'intera cache colore
# ad ogni refresh vegetazione anche se NESSUN colore era davvero cambiato — vedi
# set_vegetation_presence).
var _cell_color_cache: Dictionary = {}

# Sentinel (array vuoto, mai uguale a un source_positions valido finché non ne arriva uno) per
# forzare il primo _draw() anche se nessuna sorgente si è ancora mossa e il giorno non è ancora
# avanzato — vedi update_visibility().
var _last_drawn_positions: Array[Vector2] = []
var _last_drawn_absolute_day: int = -1
# Usato dentro _draw() per mark_seen — sempre in sync con _last_drawn_absolute_day (valorizzato
# insieme, mai altrove), tenuto separato solo per chiarezza di lettura in _draw().
var _current_absolute_day: int = -1
var _radius_squared: float = 0.0

# Contatore redraw/sec (richiesta utente, 2026-09-02 — TEMPORANEO, stesso gate SHOW_FOW_REDRAW_
# TIMING_LOGS) — incrementato in _draw() ad ogni esecuzione REALE (mai gated dall'early-out di
# update_visibility: se _draw() gira, è perché quello early-out ha già lasciato passare un cambio
# vero). Finestra di un secondo via Time.get_ticks_msec(), stampa+reset quando scaduta.
var _redraw_count_this_second: int = 0
var _redraw_count_window_start_msec: int = 0

# Step 3.1 (2026-09-03): overlay ora una texture persistente su uno Sprite2D figlio invece di
# N draw_rect()/draw_circle() immediate-mode dentro _draw() — vedi conversazione per il design
# completo (nessun documento a parte). _fog_sprite/_fog_image/_fog_texture portano SOLO il
# colore/alpha per cella (mai gli hint, vedi _hint_layer sotto): risoluzione 100x100 (1 texel =
# 1 microcella, stesse dimensioni di World.WIDTH/HEIGHT — vedi _draw() sotto) con
# texture_filter NEAREST esplicito e scale=CELL_SIZE, così lo stretch a 1000x1000px riproduce
# blocchi netti pixel-per-pixel identici ai vecchi draw_rect, senza sfumature (un default
# LINEAR erediterebbe la sfocatura del filtro di progetto). _fog_image è la copia CPU mutabile
# (set_pixel), _fog_texture è la texture GPU-side assegnata a _fog_sprite.texture, aggiornata con
# un solo .update(_fog_image) per redraw reale — Godot 4 non supporta upload parziale per
# regione, quindi anche in QUESTO passo (ancora scansione piena, nessun dirty-tracking) il costo
# di quell'update() è già lo stesso che avrà il passo 3.3: il dirty-tracking risparmierà la
# decisione per cella, non l'upload finale.
var _fog_sprite: Sprite2D
var _fog_image: Image
var _fog_texture: ImageTexture

# Nodo figlio separato per le macchie di vegetazione stantia (vedi _compute_hint_transforms) —
# aggiunto DOPO _fog_sprite in setup() (l'ordine dei figli è l'ordine di disegno in Godot 2D),
# così gli hint restano sempre sopra la texture invece di finire coperti da un blocco
# FROZEN_OVERLAY_COLOR pieno. Nessuna sottoclasse dedicata: un Node2D semplice con il segnale
# `draw` collegato a _on_hint_layer_draw sotto.
var _hint_layer: Node2D

# MultiMesh per gli hint (2026-09-17, richiesta utente — fix (C): il fix (A, dirty-flag) ha
# ridotto la FREQUENZA dei redraw del layer hint ma non il VOLUME di draw_circle() per singolo
# redraw — causa reale dell'E_OUTOFMEMORY su command_buffer_end riportato su Intel UHD integrata:
# migliaia di draw_circle() indipendenti riempivano il command buffer oltre la memoria
# disponibile. STESSA via già collaudata nel progetto per lo stesso identico problema
# (MicroCellRenderer, stone/tree/shrub): un solo cerchio unitario (raggio 1, colore
# STALE_VEGETATION_BLOB_COLOR baked nella mesh via SurfaceTool — vedi _build_hint_circle_mesh)
# scalato/posizionato per istanza, disegnato con UNA sola draw_multimesh() invece di N
# draw_circle() indipendenti — vedi _on_hint_layer_draw/_rebuild_hint_multimesh.
var _hint_circle_mesh: ArrayMesh
var _hint_multimesh: MultiMesh

# Geometria per posizione, in CACHE (2026-09-17, richiesta utente — fix (B): la geometria di un
# hint è puramente deterministica da `pos` (hash, nessun rng — vedi _compute_hint_transforms),
# quindi la stessa posizione produce sempre gli stessi Transform2D per l'intera sessione.
# Ricalcolarla ad ogni rebuild (come faceva il vecchio _draw_stale_vegetation_hint, rimosso) era
# spreco puro. Vector2i -> Array[Transform2D] (1 macchia principale + 1-2 accenti), popolata
# pigramente la prima volta che una posizione compare in _rebuild_hint_multimesh, mai invalidata.
var _hint_transform_cache: Dictionary = {}

# Vector2i -> true: MEMBERSHIP PERSISTENTE (non una lista "di questo giro" come nel passo 3.1) —
# tutte le posizioni per cui _cell_color_cache riporta ATTUALMENTE FROZEN_OVERLAY_COLOR (a
# prescindere da _vegetation_presence — vedi sotto per la differenza dal vecchio _hinted_
# positions del passo 3.3). Necessario a partire dal passo 3.3: col dirty-tracking vero, _draw()
# non rivisita più tutte le 10.000 celle ad ogni giro, quindi non può più ricostruire "quali celle
# sono a tier FROZEN ORA" da zero come faceva _pending_hint_positions nel passo 3.1. Mantenuto per
# COSTRUZIONE in ogni punto che scrive/cancella _cell_color_cache (vedi _flush_position/
# _mark_seen_and_invalidate/mark_positions_dirty), mai ricalcolato da zero.
#
# RINOMINATO da _hinted_positions al passo 3.4 (2026-09-03), con un cambio di significato reale,
# non solo cosmetico: PRIMA teneva la membership "questa cella mostra ATTUALMENTE l'hint"
# (show_hint già valutato contro _vegetation_presence al momento del cache-miss, poi cacheato
# insieme al colore) — per questo un refresh vegetazione doveva invalidare l'intera cache colore
# (nessun altro modo economico di sapere quali entry avevano uno show_hint ora stantio). ORA tiene
# solo l'appartenenza al TIER (indipendente da _vegetation_presence): _on_hint_layer_draw sotto
# incrocia questo insieme con _vegetation_presence LIVE ad ogni proprio redraw, quindi
# set_vegetation_presence non deve più toccare _cell_color_cache/_dirty_positions per niente — le
# uniche celle da ricontrollare per gli hint sono già tutte e sole quelle qui dentro.
var _frozen_tier_positions: Dictionary = {}

# Dirty-tracking vero (Step 3.3, 2026-09-03): Vector2i -> true, le posizioni il cui pixel deve
# essere riscritto nella texture al prossimo _draw() reale. Popolato SOLO nei punti che invalidano
# last_seen_by_position (vedi discussione con l'utente):
#   1. transizione in/fuori raggio (vedi _update_in_radius_dirty_delta) — SOLO il delta rispetto
#      al giro precedente, non l'intero insieme in-raggio ogni volta (quello resterebbe costoso
#      quanto oggi durante un movimento continuo, vanificando il punto di questo passo).
#   2. cambio giorno — non popola questo dizionario: usa _full_flush_pending sotto invece (vedi
#      perché lì).
#   3. prune_stale (vedi FogOfWarRenderer.mark_positions_dirty sotto, chiamato da GameScene.
#      _maybe_prune_fog_of_war_memories) — le posizioni potate esplicitamente, MAI affidandosi
#      all'invariante "terrain_memory_days è sempre il tier più lungo" (vedi commento lì).
# Il refresh vegetazione (set_vegetation_presence) NON è più un punto che invalida questo insieme
# dal passo 3.4 (2026-09-03) in poi: il colore di una cella non dipende mai da _vegetation_
# presence, solo il calcolo LIVE degli hint (vedi _frozen_tier_positions/_on_hint_layer_draw) —
# nessun pixel/texture da toccare per quel trigger, quindi nessun dirty da marcare.
# Svuotato ad ogni _draw() reale dopo il flush (vedi sotto), qualunque sia il percorso preso
# (dirty parziale o full flush).
var _dirty_positions: Dictionary = {}

# Vector2i -> true: l'insieme in-raggio (source ∪ building) COME ERA all'ultimo calcolo del delta
# (vedi _update_in_radius_dirty_delta) — confrontato contro l'insieme attuale per marcare dirty
# SOLO le celle che sono effettivamente entrate o uscite dal raggio, non l'intero insieme ad ogni
# giro (~113×N celle quasi identiche da un frame all'altro durante un movimento continuo: il caso
# più comune, e proprio quello che questo passo deve rendere economico).
var _previous_in_radius_positions: Dictionary = {}

# true = il prossimo _draw() deve ririscrivere TUTTE le 10.000 celle (ignora _dirty_positions),
# invece del solo insieme dirty — usato per gli eventi "clear totale" (cambio giorno, refresh
# vegetazione) dove capire ESATTAMENTE quali celle sono cambiate costerebbe quanto ricalcolare
# tutto (vedi _cell_color_cache = {} nei due punti che lo impostano). true di default: il primo
# _draw() reale (mai in early-out, vedi sentinel _last_drawn_positions) deve comunque scrivere
# ogni pixel la prima volta, texture appena creata da _setup_fog_texture_nodes().
var _full_flush_pending: bool = true

# true = il PROSSIMO _draw() deve rimandare il flush di UN turno (2026-09-18, richiesta utente —
# bugfix generale "renderer creato con posizioni non aggiornate", vedi setup()/_draw() sotto),
# consumato alla prima occasione. CORREZIONE (stesso giorno, richiesta utente — "col gioco in
# pausa il fog non si disegna finché non premo play"): prima confrontava Engine.
# get_process_frames() col frame di creazione, ma quel contatore NON avanza a gioco fermo, quindi
# il rinvio non si risolveva mai finché non si toglieva la pausa. call_deferred("queue_redraw") in
# _draw() sotto non dipende da SceneTree.paused — è la stessa coda di chiamate differite di basso
# livello che gira comunque una volta per iterazione del motore, quindi risolve il rinvio anche in
# pausa, senza perdere la garanzia "mai il flush nello stesso istante di creazione".
var _first_draw_deferred: bool = true

# Dirty-flag per il layer hint (2026-09-17, richiesta utente — bugfix DXGI_ERROR_DEVICE_REMOVED su
# Intel UHD): _draw() sotto chiamava _hint_layer.queue_redraw() INCONDIZIONATAMENTE ad ogni proprio
# redraw — cioè ad ogni frame in cui il player si muove, vedi update_visibility() — quindi
# _on_hint_layer_draw ridisegnava migliaia di draw_circle() per frame anche quando
# _frozen_tier_positions/_vegetation_presence non erano cambiati dal frame precedente. STESSO
# idioma di _full_flush_pending sopra: true di default (il primo _draw() reale deve comunque
# popolare il layer hint la prima volta), marcato true SOLO nei punti che scrivono DAVVERO
# _frozen_tier_positions o _vegetation_presence (_flush_position su cache-miss, _mark_seen_and_
# invalidate quando l'erase rimuove effettivamente un'entry, mark_positions_dirty,
# set_vegetation_presence), azzerato SOLO da _draw() dopo aver inoltrato il redraw al layer hint —
# nessun altro punto lo rimette a false, per non rischiare di "consumare" un redraw dovuto senza
# che il layer hint l'abbia davvero eseguito.
var _hint_layer_dirty: bool = true

# Contatori diagnostici TEMPORANEI per [FOW HINT COUNT] (2026-09-17, richiesta utente — vedi
# DebugLogging.SHOW_FOW_HINT_REDRAW_LOGS) — STESSO idioma per-secondo di _redraw_count_this_second/
# _redraw_count_window_start_msec sotto, ma per il layer hint. AGGIORNATI dopo il fix (C) (richiesta
# esplicita utente — "conta le primitive effettivamente emesse dopo l'accorpamento, non più i
# draw_circle logici"): _hint_instances_this_second conta le istanze-cerchio disegnate dal
# MultiMesh (il numero direttamente comparabile col vecchio "draw_circle/sec", 1 istanza = 1
# vecchio draw_circle), _hint_triangles_this_second il conteggio REALE di primitive GPU
# (istanze × HINT_CIRCLE_SEGMENTS) — entrambi aggregati per secondo, non per singola chiamata.
var _hint_draws_this_second: int = 0
var _hint_instances_this_second: int = 0
var _hint_triangles_this_second: int = 0
var _hint_count_window_start_msec: int = 0

# Accumulatore ISTANZA (non più locale a _draw() come nei passi 3.1/3.2): il lavoro che finiva
# qui dentro ora avviene anche fuori da _draw() (mark_seen in update_visibility/
# set_building_visible_positions, vedi _mark_seen_and_invalidate) — un accumulatore locale a
# _draw() perderebbe quella quota. Letto e resettato a 0 dentro il print di _draw() sotto, così
# ogni stampa riflette esattamente il lavoro FogOfWarMemory svolto dall'ultima stampa, ovunque sia
# avvenuto. Sostituisce _decision_usec/_draw_call_usec dei passi 3.1/3.2: quella ripartizione
# perde senso ora che il grosso della decisione (mark_seen) non vive più dentro _draw() — il
# nuovo celle_processate nel print (vedi sotto) è la metrica comparabile che la sostituisce.
var _memory_lookup_usec: int = 0


# DEBUG TEMPORANEO [FOW DIAG] — rimuovere. Macrocella e provenienza di QUESTA istanza (vedi
# setup() sotto) — solo per correlare i log [FOW DIAG] con "quale renderer, creato da dove",
# nessun consumatore di produzione li legge.
var _debug_macro_coords: Vector2i = Vector2i(999999, 999999)
var _debug_created_from: String = "?"

# DEBUG TEMPORANEO [FOW DIAG] — rimuovere. Contesto (id/nome/posizione grezza/home_macro_coords)
# degli human_individuals dietro le attuali source_positions, NELLO STESSO ORDINE — popolato da
# GameScene via set_debug_source_context() subito dopo ogni update_visibility() (vedi
# GameScene._debug_source_context_for_cell), solo quando DebugLogging.SHOW_FOW_DIAG_LOGS è attivo
# (altrimenti resta vuoto, GameScene non fa nemmeno il lavoro di costruirlo).
var _debug_source_context: Array = []


# p_fog_of_war_memory: unico parametro rimasto (Step 4, 2026-09-02 — RIMOSSO p_individual: questo
# renderer non è più legato a un singolo individuo/proxy, vedi source_positions sopra). Chiamato
# UNA VOLTA per istanza, all'attivazione della cella (GameScene._activate_live_cell) — mai più
# ri-chiamato ad ogni cambio di bersaglio (il vecchio GameScene._rebind_fog_bindings, rimosso: non
# serve più, update_visibility() sotto riceve le posizioni corrette ogni frame indipendentemente da
# chi sia il bersaglio corrente).
#
# p_debug_macro_coords/p_debug_created_from: DEBUG TEMPORANEO [FOW DIAG] — rimuovere. Parametri
# opzionali (default innocuo, nessun cambio per chi non li passa) usati solo per popolare
# _debug_macro_coords/_debug_created_from sopra e stampare il log di creazione sotto.
func setup(p_fog_of_war_memory: FogOfWarMemory, folk: Folk, p_debug_macro_coords: Vector2i = Vector2i(999999, 999999), p_debug_created_from: String = "?") -> void:
	fog_of_war_memory = p_fog_of_war_memory
	# Ri-letta ad ogni setup() (non solo alla creazione del nodo): FogOfWarCalculator cachea già il
	# caricamento, quindi rileggere qui è economico e garantisce che un cambio del .tres a runtime
	# o le idee già completate dal popolo (vedi FogOfWarRules) arrivino a ogni cella che si attiva.
	detail_memory_days = FogOfWarCalculator.get_detail_memory_days(folk)
	resource_memory_days = FogOfWarCalculator.get_resource_memory_days(folk)
	terrain_memory_days = FogOfWarCalculator.get_terrain_memory_days(folk)
	_radius_squared = visibility_radius * visibility_radius
	_setup_fog_texture_nodes()
	# _first_draw_deferred parte già true dalla dichiarazione del campo (2026-09-18, richiesta
	# utente — bugfix generale, vedi _draw()): nessuna assegnazione da fare qui, indipendentemente
	# da CHI ha chiamato setup() (_activate_live_cell, _update_live_neighbor, o un futuro terzo
	# punto) — _draw() sotto rimanda da sé il primissimo flush pieno di UN turno.
	queue_redraw()

	# DEBUG TEMPORANEO [FOW DIAG] — rimuovere (requisito 1: "alla creazione di un
	# FogOfWarRenderer: quale macrocella, da quale funzione è stato creato, e se parte con flush
	# pieno").
	_debug_macro_coords = p_debug_macro_coords
	_debug_created_from = p_debug_created_from
	if DebugLogging.ENABLED and DebugLogging.SHOW_FOW_DIAG_LOGS:
		print("[FOW DIAG] setup(): FogOfWarRenderer creato per macrocella %s da '%s' — full_flush_pending=%s" % [
			str(_debug_macro_coords), _debug_created_from, str(_full_flush_pending)
		])


# DEBUG TEMPORANEO [FOW DIAG] — rimuovere. Chiamato da GameScene subito dopo update_visibility()
# (vedi GameScene._debug_source_context_for_cell) — vedi campo _debug_source_context sopra.
func set_debug_source_context(contexts: Array) -> void:
	_debug_source_context = contexts


# Chiamato una sola volta da setup() sopra (mai da _ready(): questo nodo è sempre creato via
# .new() da GameScene._activate_live_cell, mai istanziato da una scena — vedi commento in testa
# al file). Crea i due figli del passo 3.1 (vedi campi sopra): _fog_sprite PRIMA (texture
# 100x100 = World.WIDTH/HEIGHT, NEAREST esplicito, scale=CELL_SIZE per coprire 1000x1000px con
# blocchi netti), _hint_layer DOPO (sopra nell'ordine di disegno). Immagine iniziale non
# riempita esplicitamente: il primo _draw() reale (mai in early-out, vedi sentinel
# _last_drawn_positions) scrive comunque OGNI pixel in questo passo (scansione piena invariata),
# quindi il default di Image.create() non è mai visibile.
func _setup_fog_texture_nodes() -> void:
	# create_empty(), non il deprecato Image.create() (Godot 4.3+) — stessa firma, solo il nome è
	# cambiato.
	_fog_image = Image.create_empty(World.WIDTH, World.HEIGHT, false, Image.FORMAT_RGBA8)
	_fog_texture = ImageTexture.create_from_image(_fog_image)

	_fog_sprite = Sprite2D.new()
	_fog_sprite.centered = false
	_fog_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fog_sprite.scale = Vector2(CELL_SIZE, CELL_SIZE)
	_fog_sprite.texture = _fog_texture
	add_child(_fog_sprite)

	_hint_layer = Node2D.new()
	_hint_layer.draw.connect(_on_hint_layer_draw)
	add_child(_hint_layer)

	# MultiMesh hint (fix C, 2026-09-17) — vedi campi sopra. mm.mesh fisso, instance_count parte
	# da 0: _rebuild_hint_multimesh() lo riempie SOLO quando _hint_layer_dirty è true (fix A).
	_hint_circle_mesh = _build_hint_circle_mesh()
	_hint_multimesh = MultiMesh.new()
	_hint_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_hint_multimesh.mesh = _hint_circle_mesh
	_hint_multimesh.instance_count = 0


# Chiamato da GameScene._refresh_resource_visuals con le stesse vegetation_positions appena date
# a MicroCellRenderer.set_vegetation_positions — Vector3i (TREE/SHRUB) ridotto a Vector2i (lotto);
# GRASS (già Vector2i di suo, un lotto = un'unica entità, vedi VegetationPositionService) inclusa
# dal 2026-09-04 — vedi il campo _vegetation_presence sopra per il perché.
func set_vegetation_presence(positions: Dictionary) -> void:
	_vegetation_presence.clear()
	for individual_key in positions.get(GameTypes.WorldObjectType.TREE, []):
		_vegetation_presence[Vector2i(individual_key.x, individual_key.y)] = true
	for individual_key in positions.get(GameTypes.WorldObjectType.SHRUB, []):
		_vegetation_presence[Vector2i(individual_key.x, individual_key.y)] = true
	# GRASS (2026-09-04, vedi campo _vegetation_presence sopra per il perché) — entry già Vector2i
	# di suo (un lotto, vedi VegetationPositionService), la conversione Vector2i(...) qui sotto è
	# quindi un no-op innocuo, tenuta solo per restare identica alle due righe sopra.
	for individual_key in positions.get(GameTypes.WorldObjectType.GRASS, []):
		_vegetation_presence[Vector2i(individual_key.x, individual_key.y)] = true
	# Step 3.4 (2026-09-03): NESSUN tocco a _cell_color_cache/_dirty_positions/_full_flush_pending
	# — il colore di una cella non dipende MAI da _vegetation_presence (solo dai tre tier di
	# freshness), quindi la texture persistente resta valida esattamente com'è. Il solo hint può
	# dipendere da _vegetation_presence, ed è ora calcolato LIVE da _on_hint_layer_draw incrociando
	# _frozen_tier_positions (persistente, indipendente da questo campo) con _vegetation_presence
	# appena riscritta sopra — nessun bisogno di invalidare nulla qui per farlo scattare, basta
	# far ridisegnare il solo layer hint (immediate-mode, ricostruito da zero ad ogni suo
	# queue_redraw() comunque). Il padre (_draw(), pixel/texture/upload) NON viene invocato da
	# questo trigger: prima di questo passo lo era sempre, tramite _full_flush_pending.
	#
	# _hint_layer_dirty = true (2026-09-17, richiesta utente — bugfix DXGI_ERROR_DEVICE_REMOVED):
	# bookkeeping, questo trigger resta comunque IMMEDIATO tramite la queue_redraw() diretta sotto
	# (invariata) — questo è uno dei pochi eventi realmente rari che devono aggiornare gli hint
	# indipendentemente dal ciclo _draw() del padre (che potrebbe non girare affatto se il player è
	# fermo). Marcare il flag qui non cambia la cadenza di QUESTO trigger, serve solo a restare
	# coerenti se in futuro _draw() dovesse girare comunque nello stesso frame.
	#
	# _rebuild_hint_multimesh() ESPLICITO (2026-09-17, fix C): dal momento che il MultiMesh viene
	# ricostruito SOLO quando qualcuno lo chiede (non più dentro _on_hint_layer_draw, che oggi si
	# limita a un draw_multimesh() sul contenuto già pronto), questo trigger deve chiamarlo
	# esplicitamente PRIMA di riavviare il redraw — altrimenti queue_redraw() risveglierebbe
	# _on_hint_layer_draw sul contenuto VECCHIO, mai aggiornato alla nuova _vegetation_presence.
	_hint_layer_dirty = true
	_rebuild_hint_multimesh()
	_hint_layer.queue_redraw()


# Un lotto rimasto senza piante dopo un taglio (2026-10-24, progetto B fase 2a — VegetationCutPatchService): toglie solo
# quello, senza riscrivere tutta la presenza; stesso aggiornamento degli hint di set_vegetation_presence.
func remove_vegetation_presence(lot: Vector2i) -> void:
	if not _vegetation_presence.erase(lot):
		return
	_hint_layer_dirty = true
	_rebuild_hint_multimesh()
	_hint_layer.queue_redraw()


func set_building_visible_positions(positions: Dictionary) -> void:
	# Visibilità degli edifici cambiata: l'elenco delle microcelle entrate non vale più (2026-10-04).
	if positions != _building_visible_positions:
		_reset_newly_visible_log()
	_building_visible_positions = positions
	# Con la memoria le celle nuove entrano nell'insieme animali tramite _mark_seen_and_invalidate
	# sotto; senza memoria (difensivo) l'insieme è il solo raggio e va ricostruito.
	if fog_of_war_memory == null:
		_animal_visible_cache_valid = false
	# Step 3.3: prima del passo 3.3, mark_seen per le celle in-raggio girava DENTRO _draw(), quindi
	# QUALUNQUE trigger di redraw (compreso questo, che chiama sempre queue_redraw() senza early-
	# out) lo eseguiva indirettamente. Ora che mark_seen vive fuori da _draw() (vedi
	# _mark_seen_for_current_in_radius_positions), questo punto deve chiamarlo esplicitamente —
	# altrimenti un edificio appena costruito coprirebbe correttamente le celle di pixel
	# trasparenti (vedi delta sotto) ma last_seen_by_position per quelle celle resterebbe stantio
	# fino al prossimo update_visibility() con posizione o giorno cambiati. Stesso principio per
	# _update_in_radius_dirty_delta: l'insieme in-raggio può essere cambiato anche qui, non solo
	# da update_visibility().
	_mark_seen_for_current_in_radius_positions()
	_update_in_radius_dirty_delta()
	queue_redraw()


# Step 3.3 (2026-09-03) — quarto trigger del dirty-tracking (FogOfWarMemory.prune_stale, tramite
# GameScene._maybe_prune_fog_of_war_memories, SOLO per macrocelle attualmente vive). `positions`
# sono le posizioni appena rimosse da last_seen_by_position: il loro tier/colore cacheato potrebbe
# essere stantio (in teoria sempre già corretto oggi, dato che prune_stale rimuove solo entry già
# oltre il tier più lungo — vedi discussione con l'utente — ma questo metodo non si affida a
# quell'invariante, la ricalcola sempre da zero).
# L'insieme "visibile in dettaglio" (compute_visible_positions) è cambiato per un motivo esterno al raggio e al giorno
# (2026-10-01: pavimento delle zone di lavoro in FogOfWarMemory): alza visible_set_version, così chi confronta la
# versione rifà il refresh della vegetazione. Evento raro, nessun ricalcolo qui.
func invalidate_visible_set() -> void:
	visible_set_version += 1
	_reset_newly_visible_log()


# Il popolo ha completato un'idea mentre questa cella è viva (2026-11-03, richiesta utente — con Insegnamento orale si
# scorda più tardi): rilegge i giorni e, se sono cambiati, ricalcola velo e insieme visibile come a un cambio di giorno.
# Le celle viste entro i giorni nuovi tornano ricordate (scelta dell'utente). Niente da fare per le altre idee.
func refresh_memory_days(folk: Folk) -> void:
	var detail_days := FogOfWarCalculator.get_detail_memory_days(folk)
	var resource_days := FogOfWarCalculator.get_resource_memory_days(folk)
	var terrain_days := FogOfWarCalculator.get_terrain_memory_days(folk)
	if detail_days == detail_memory_days and resource_days == resource_memory_days and terrain_days == terrain_memory_days:
		return
	detail_memory_days = detail_days
	resource_memory_days = resource_days
	terrain_memory_days = terrain_days
	_cell_color_cache = {}
	_full_flush_pending = true
	_animal_visible_cache_valid = false
	invalidate_visible_set()
	queue_redraw()


func mark_positions_dirty(positions: Array[Vector2i]) -> void:
	if positions.is_empty():
		return
	for pos in positions:
		_cell_color_cache.erase(pos)
		_frozen_tier_positions.erase(pos)
		_dirty_positions[pos] = true
	# Evento raro (potatura periodica) — marca sempre il flag hint (2026-09-17, richiesta utente —
	# bugfix DXGI_ERROR_DEVICE_REMOVED, vedi _hint_layer_dirty): l'early-out su positions.is_empty()
	# sopra copre già il caso "nessun lavoro reale", quindi qui non serve un controllo più fine sul
	# singolo erase come in _mark_seen_and_invalidate (chiamato ogni frame, quello sì).
	_hint_layer_dirty = true
	queue_redraw()


# Da chiamare ogni frame da GameScene._process, con le posizioni LOCALI già tradotte per QUESTA
# cella (vedi GameScene._relevant_source_positions_for_cell) — Step 4 FoW multi-sorgente,
# 2026-09-02: `positions` sostituisce quello che prima era letto da `individual.position`.
# source_positions viene aggiornato SEMPRE (economico, un semplice assegnamento), anche quando il
# resto del metodo fa early-out — compute_visible_positions()/_draw() lo leggono entrambi come
# campo, mai come parametro (indispensabile per _draw(), richiamato dal motore di rendering via
# queue_redraw() senza poter passare argomenti), quindi deve restare sempre fresco indipendentemente
# da quando/se scatta un vero redraw.
#
# Early-out (confronto array, non un singolo Vector2 come prima) se NÉ le posizioni NÉ il giorno
# sono cambiati dall'ultimo redraw — il caso comune "nessuna sorgente vicina si è mossa, stesso
# giorno" non ridisegna nulla, non solo non ricalcola: queue_redraw() stesso non viene chiamato.
# Dato che oggi un solo individuo alla volta può muoversi (il bersaglio corrente — vedi
# GameScene._set_movement_target), questo early-out si comporta esattamente come prima: si rompe
# solo quando IL bersaglio si muove, non più spesso solo perché ora N sorgenti sono modellate.
#
# Il giorno, non solo le posizioni, fa scattare il redraw: senza questo, sorgenti ferme per
# più giorni marcherebbero last_seen_by_position una volta sola (al giorno di arrivo) invece di
# continuare ad aggiornarlo ogni giorno in cui stanno davvero ancora osservando quelle celle —
# essenziale ora che le tre soglie di decadimento confrontano proprio questo timestamp: senza
# il refresh giornaliero, restare fermi troppo a lungo farebbe scadere per errore anche i tier
# più veloci (detail/resource) sulle celle sotto i propri piedi.
func update_visibility(current_absolute_day: int, positions: Array[Vector2]) -> void:
	source_positions = positions
	var position_changed := not _positions_equal(positions, _last_drawn_positions)
	var day_changed := current_absolute_day != _last_drawn_absolute_day
	if not position_changed and not day_changed:
		return
	var previous_absolute_day := _last_drawn_absolute_day
	# Solo se le posizioni sono DAVVERO cambiate (non se è cambiato solo il giorno): si rifanno i cerchi
	# delle sole persone che hanno cambiato microcella, raccogliendo le celle entrate/uscite dall'insieme.
	var entered: Dictionary = {}
	var exited: Dictionary = {}
	if position_changed:
		_update_source_discs(_last_drawn_positions, positions, entered, exited)
	_last_drawn_positions = positions.duplicate()
	_last_drawn_absolute_day = current_absolute_day
	_current_absolute_day = current_absolute_day
	# Clear totale della cache tier/colore (vedi _cell_color_cache) SOLO se è cambiato il giorno —
	# il decadimento dei tre tier dipende dal giorno corrente, determinare quali celle hanno appena
	# superato una soglia costerebbe quanto ricalcolare tutto, quindi più semplice svuotare tutto
	# (O(1), evento raro — una volta al giorno simulato) e lasciare che _draw() la ripopoli pigra.
	# Il solo position_changed (il caso comune, quasi ogni frame durante il movimento) NON tocca
	# questa cache: le celle fuori raggio non vengono mai riviste da mark_seen solo perché qualcuno
	# si è mosso altrove, il loro tier resta valido — è esattamente il costo che la cache elimina.
	#
	# Step 3.3: cambio giorno → _full_flush_pending (non _dirty_positions): sapere ESATTAMENTE
	# quali celle fuori raggio hanno appena superato una soglia costerebbe quanto ricalcolare tutto
	# (stesso ragionamento di sopra sulla cache), quindi un flush pieno resta la scelta più
	# semplice per un evento raro (una volta al giorno simulato) — vedi campo _full_flush_pending.
	if day_changed:
		_cell_color_cache = {}
		_full_flush_pending = true
		# Cambio giorno: le entry di memoria possono essere scadute (l'insieme visibile puo' ridursi) — vedi
		# visible_set_version. Dal 2026-10-24 (progetto B fase 3) le celle uscite si annotano una per una
		# (_log_memory_exits, sotto, dopo il mark_seen); si azzera tutto solo senza memoria, col giorno andato indietro o
		# con un salto di molti giorni. La disponibilita' stagionale cambia solo ai checkpoint, che ridisegnano per intero.
		if fog_of_war_memory == null or previous_absolute_day < 0 or current_absolute_day < previous_absolute_day \
				or current_absolute_day - previous_absolute_day > MEMORY_EXIT_MAX_DAY_GAP:
			visible_set_version += 1
			_reset_newly_visible_log()
			previous_absolute_day = -1
		# Stesso motivo per l'insieme animali (dettaglio fresco): ricostruito alla prossima richiesta.
		_animal_visible_cache_valid = false
	# Senza memoria l'insieme visibile e' il solo insieme in raggio, che cambia con le posizioni: nessuna
	# cella "fresca" su cui contare, quindi ogni cambio di posizione conta (caso non atteso in pratica, una
	# cella viva ha sempre la sua FogOfWarMemory — vedi GameScene._activate_live_cell).
	if position_changed and fog_of_war_memory == null:
		visible_set_version += 1
		_reset_newly_visible_log()
		_animal_visible_cache_valid = false
	# mark_seen per l'insieme in-raggio CORRENTE — SEMPRE quando non c'è early-out (posizione O
	# giorno cambiati), mai gated da position_changed da solo: una sorgente ferma per più giorni
	# deve comunque continuare a rinfrescare last_seen_by_position ogni giorno simulato (vedi
	# commento originale su "Il giorno, non solo le posizioni..." più sotto in questo file/nella
	# cronologia). Step 3.3: non scrive più pixel qui dentro (quello è compito del delta sotto/del
	# flush in _draw()) — solo last_seen_by_position + invalidazione cache/hint mirata.
	#
	# 2026-12-06: la memoria lavora a giorni, quindi una cella rimasta in raggio è già stata segnata oggi (quando è
	# entrata, o al cambio giorno). Col solo spostamento basta segnare le celle appena entrate; il giro su tutto
	# l'insieme resta al cambio giorno.
	if day_changed:
		_mark_seen_for_current_in_radius_positions()
	else:
		_mark_seen_entered_positions(entered)
	if day_changed and previous_absolute_day >= 0:
		_log_memory_exits(previous_absolute_day, current_absolute_day)
	# Il delta in-raggio dipende SOLO da quali posizioni sono in raggio, non dal giorno — se è cambiato solo il
	# giorno l'insieme in-raggio è identico a prima (e _full_flush_pending sopra copre già tutto). Dal 2026-12-06
	# il delta arriva già fatto dai cerchi a pezzi (entered/exited), senza confrontare l'insieme intero.
	if position_changed:
		_apply_source_delta(entered, exited)
	queue_redraw()


# Cerchi a pezzi (vedi _source_cell_counts). Con lo stesso numero di sorgenti si rifanno solo i cerchi di chi ha cambiato
# microcella; con un numero diverso (nascita, morte, qualcuno entrato o uscito dalla cella, primo giro) si rifanno tutti.
# In entered/exited finisce solo il cambio netto: una cella uscita da un cerchio e rientrata in un altro nello stesso
# giro non compare in nessuno dei due.
func _update_source_discs(old_positions: Array[Vector2], new_positions: Array[Vector2], entered: Dictionary, exited: Dictionary) -> void:
	if old_positions.size() != new_positions.size() or _source_discs.size() != new_positions.size():
		var old_visible: Dictionary = _source_visible_positions
		_source_cell_counts = {}
		_source_discs = []
		for p in new_positions:
			var disc: Array[Vector2i] = _disc_cells(p)
			_source_discs.append(disc)
			for c in disc:
				_source_cell_counts[c] = int(_source_cell_counts.get(c, 0)) + 1
		var new_visible: Dictionary = {}
		for c in _source_cell_counts:
			new_visible[c] = true
			if not old_visible.has(c):
				entered[c] = true
		for c in old_visible:
			if not new_visible.has(c):
				exited[c] = true
		_source_visible_positions = new_visible
		return
	for i in range(new_positions.size()):
		if Vector2i(new_positions[i].floor()) == Vector2i(old_positions[i].floor()):
			continue
		for c in _source_discs[i]:
			var left: int = int(_source_cell_counts[c]) - 1
			if left <= 0:
				_source_cell_counts.erase(c)
				_source_visible_positions.erase(c)
				if entered.has(c):
					entered.erase(c)
				else:
					exited[c] = true
			else:
				_source_cell_counts[c] = left
		var disc: Array[Vector2i] = _disc_cells(new_positions[i])
		_source_discs[i] = disc
		for c in disc:
			var count: int = int(_source_cell_counts.get(c, 0))
			if count == 0:
				_source_visible_positions[c] = true
				if exited.has(c):
					exited.erase(c)
				else:
					entered[c] = true
			_source_cell_counts[c] = count + 1


# mark_seen delle sole celle appena entrate nel raggio delle persone. Quelle già coperte da un edificio erano in raggio
# anche prima (segnate allora), come nella guardia di _mark_seen_for_current_in_radius_positions.
func _mark_seen_entered_positions(entered: Dictionary) -> void:
	if fog_of_war_memory == null:
		return
	for pos in entered:
		if _building_visible_positions.has(pos):
			continue
		_mark_seen_and_invalidate(pos)


# Delta in-raggio dai soli cambi dei cerchi: stesso risultato di _update_in_radius_dirty_delta (le celle coperte da un
# edificio restano in raggio comunque, quindi non cambiano), ma senza ricostruire e confrontare l'insieme intero.
func _apply_source_delta(entered: Dictionary, exited: Dictionary) -> void:
	for pos in entered:
		if _building_visible_positions.has(pos):
			continue
		_dirty_positions[pos] = true # entrata nel raggio: da trasparente
		_previous_in_radius_positions[pos] = true
	for pos in exited:
		if _building_visible_positions.has(pos):
			continue
		_dirty_positions[pos] = true # uscita dal raggio: da ricalcolare
		_previous_in_radius_positions.erase(pos)


# Step 3.3 — mark_seen per TUTTE le posizioni attualmente in raggio (source ∪ building), chiamato
# da ogni punto che prima si affidava a un _draw() imminente per farlo indirettamente (vedi
# update_visibility sopra e set_building_visible_positions sotto) — mark_seen stesso non vive più
# dentro _draw() dal passo 3.3 in poi, quindi ogni chiamante deve invocarlo esplicitamente.
# Building DOPO source con guardia (stesso principio già in uso nello splat) per non processare
# due volte una cella coperta da entrambe le sorgenti.
func _mark_seen_for_current_in_radius_positions() -> void:
	if fog_of_war_memory == null:
		return
	for pos in _source_visible_positions:
		_mark_seen_and_invalidate(pos)
	for pos in _building_visible_positions:
		if _source_visible_positions.has(pos):
			continue
		_mark_seen_and_invalidate(pos)


# mark_seen di UNA cella + invalidazione mirata di cache/tier (vedi _cell_color_cache/
# _frozen_tier_positions sopra) — questo è l'UNICO momento in cui last_seen_by_position[pos] di
# questa cella cambia per "è ora vista dal vivo": qualunque tier fosse cacheato da prima è ora
# stantio (quando la cella uscirà di nuovo dal raggio, dovrà essere ricalcolato da zero contro il
# nuovo last_seen, vedi _flush_position). Una cella in-raggio non può mai essere a tier FROZEN (è
# "live", nessun overlay) quindi _frozen_tier_positions.erase è sempre corretto qui, mai
# condizionale.
#
# Guardia sul valore di ritorno di erase() (2026-09-17, richiesta utente — bugfix DXGI_ERROR_
# DEVICE_REMOVED, vedi _hint_layer_dirty): questa funzione gira per OGNI posizione in-raggio ad
# OGNI FRAME (chiamata da _mark_seen_for_current_in_radius_positions, a sua volta da
# update_visibility ad ogni frame di movimento) — quasi sempre `pos` non è mai stata a tier FROZEN
# (vedi commento sopra: una cella in-raggio non lo è mai), quindi l'erase è quasi sempre un no-op.
# Dictionary.erase() ritorna true SOLO se ha davvero rimosso una entry — marcare il flag hint solo
# in quel caso evita di riportarlo "sporco" ad ogni singolo frame per un'operazione che nella
# stragrande maggioranza dei casi non cambia nulla (esattamente il bug che questo fix corregge).
func _mark_seen_and_invalidate(pos: Vector2i) -> void:
	# Cella che ENTRA in raggio (non era nell'insieme in-raggio del giro precedente: _previous_in_radius_
	# positions e' aggiornato da _update_in_radius_dirty_delta, sempre DOPO questa funzione) e non era gia'
	# fresca in memoria: l'insieme visibile cresce di una cella — vedi visible_set_version. Una cella gia'
	# in raggio al giro prima e' per costruzione fresca (mark_seen di oggi), quindi qui non si ricontrolla.
	if not _previous_in_radius_positions.has(pos) \
			and not fog_of_war_memory.is_resource_fresh(pos, _current_absolute_day, resource_memory_days):
		_log_visible_change(pos, VISIBLE_CHANGE_ENTERED)
	var _mem_start := Time.get_ticks_usec()
	fog_of_war_memory.mark_seen(pos, _current_absolute_day)
	_memory_lookup_usec += Time.get_ticks_usec() - _mem_start
	# Appena vista = dettaglio fresco: gli animali qui si vedono da subito (vedi
	# _animal_visible_positions). Innocuo anche a cache non valida (la ricostruzione la includerebbe).
	_animal_visible_positions[pos] = true
	_cell_color_cache.erase(pos)
	if _frozen_tier_positions.erase(pos):
		_hint_layer_dirty = true


# Step 3.3 — calcola il delta (entrate/uscite) tra l'insieme in-raggio (source ∪ building) di
# QUESTO giro e quello del giro precedente (_previous_in_radius_positions), marcando dirty SOLO le
# celle che sono davvero cambiate: una cella che resta in raggio per più frame di fila (il caso
# comune durante un movimento continuo) è già trasparente da prima, riscriverla ogni volta
# sarebbe lavoro sprecato — esattamente il costo che questo passo elimina. Chiamato da
# update_visibility() (quando position_changed) e da set_building_visible_positions() (sempre,
# l'insieme edifici può cambiare indipendentemente dalla posizione del player).
func _update_in_radius_dirty_delta() -> void:
	var current_in_radius: Dictionary = {}
	for pos in _source_visible_positions:
		current_in_radius[pos] = true
	for pos in _building_visible_positions:
		current_in_radius[pos] = true
	for pos in current_in_radius:
		if not _previous_in_radius_positions.has(pos):
			_dirty_positions[pos] = true # entrata nel raggio: da trasparente
	for pos in _previous_in_radius_positions:
		if not current_in_radius.has(pos):
			_dirty_positions[pos] = true # uscita dal raggio: da ricalcolare (cache già assente)
	_previous_in_radius_positions = current_in_radius


# Ottimizzazione "splat" (richiesta utente, 2026-09-02 — vedi _source_visible_positions sopra per
# il perché): invece di testare tutte le 10.000 celle contro ogni sorgente, per ciascuna sorgente
# si marcano SOLO le microcelle nel proprio bounding box ±visibility_radius (poi un test di
# distanza vero per scartare gli angoli del quadrato che escono dal cerchio) — O(N × ~113) invece
# di O(10.000 × N). `visible.has(pos): continue` evita di ri-testare una cella già marcata da una
# sorgente precedente (utile quando più sorgenti sono vicine tra loro, es. un gruppo appena nato).
# Dal 2026-12-06 un cerchio per sorgente (vedi _update_source_discs), non più l'unione di tutti in un colpo.
func _disc_cells(source_pos: Vector2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var min_x := int(floor(source_pos.x - visibility_radius))
	var max_x := int(ceil(source_pos.x + visibility_radius))
	var min_y := int(floor(source_pos.y - visibility_radius))
	var max_y := int(ceil(source_pos.y + visibility_radius))
	for y in range(maxi(min_y, 0), mini(max_y + 1, World.HEIGHT)):
		for x in range(maxi(min_x, 0), mini(max_x + 1, World.WIDTH)):
			var cell_center := Vector2(x + 0.5, y + 0.5)
			if cell_center.distance_squared_to(source_pos) <= _radius_squared:
				cells.append(Vector2i(x, y))
	return cells


# Confronto per valore (non riferimento): due chiamate consecutive di update_visibility passano
# quasi sempre array NUOVI (GameScene._relevant_source_positions_for_cell ne costruisce uno fresco
# ogni frame), quindi `==` per riferimento non basterebbe mai a riconoscere "stesso contenuto".
# Ordine rilevante (non un confronto per insieme): human_individuals viene iterato sempre nello
# stesso ordine da GameScene, quindi due chiamate con lo stesso contenuto hanno sempre lo stesso
# ordine — nessun bisogno di un confronto più costoso order-independent.
#
# Per microcella, non per posizione esatta (2026-12-06, scatti 3D: gs_nebbia 4-6 ms a ogni fotogramma): con il villaggio in
# movimento quasi ogni fotogramma qualcuno si sposta di una frazione, e ogni volta si rifacevano cerchio di vista, mark_seen
# e delta di tutte le persone. Conta solo la microcella in cui sta ciascuno: il cerchio si aggiorna quando qualcuno ne
# cambia una (il bordo segue la persona con al più una microcella di ritardo, invisibile a quella scala).
func _positions_equal(a: Array[Vector2], b: Array[Vector2]) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if Vector2i(a[i].floor()) != Vector2i(b[i].floor()):
			return false
	return true


# Visibile ADESSO (2026-12-01, richiesta utente — la banda si ferma appena il villaggio la vede): `pos` è dentro il raggio
# di vista attuale di una sorgente (persona) o di un edificio, cioè il velo lì è trasparente. Non basta "vista oggi" in
# memoria: quella vale per tutta la giornata, anche dopo che chi guardava se n'è andato.
func is_in_radius_now(pos: Vector2i) -> bool:
	return _source_visible_positions.has(pos) or _building_visible_positions.has(pos)


# Test per-istanza degli animali (AnimalGroupRenderer, a ogni frame): true se in `pos` il velo è
# trasparente (in raggio) o a recent_overlay_alpha (dettaglio fresco) — mai per la sola memoria
# risorse/terreno né sul nero. Lookup O(1) sulla cache _animal_visible_positions, ricostruita solo
# quando invalidata (vedi lì).
func is_animal_visible_at(pos: Vector2i) -> bool:
	if not _animal_visible_cache_valid:
		_rebuild_animal_visible_positions()
	return _animal_visible_positions.has(pos)


func _rebuild_animal_visible_positions() -> void:
	_animal_visible_positions.clear()
	for pos in _source_visible_positions:
		_animal_visible_positions[pos] = true
	for pos in _building_visible_positions:
		_animal_visible_positions[pos] = true
	if fog_of_war_memory != null:
		for pos in fog_of_war_memory.last_seen_by_position:
			if fog_of_war_memory.is_detail_fresh(pos, _current_absolute_day, detail_memory_days):
				_animal_visible_positions[pos] = true
	_animal_visible_cache_valid = true


# Proposta 2: insieme delle posizioni (Vector2i) in cui un individuo di vegetazione sarebbe
# comunque disegnato IN DETTAGLIO da _draw() — usato da GameScene._refresh_resource_visuals per
# filtrare cosa passare al rebuild MultiMesh, invece di costruire un'istanza per OGNI posizione
# anche quando il FoW la coprirebbe comunque. Una posizione FUORI da questo insieme finisce in uno
# dei due tier che nascondono per intero il blob vero, qualunque cosa ci sia sotto:
# FROZEN_OVERLAY_COLOR + hint sintetico (risorse scadute, terreno ancora fresco) o OVERLAY_COLOR
# pieno (anche terreno scaduto) — costruire il vero blob lì è lavoro sprecato. Replica ESATTAMENTE
# la stessa soglia di _draw() (in_radius O risorse fresche — mai bisogno di controllare anche
# "dettaglio fresco" a parte: stesso timestamp, soglia più corta, quindi già incluso quando risorse
# è fresco, vedi FogOfWarMemory._is_within_memory) — un'unica definizione di "visibile in
# dettaglio", mai una seconda copia della logica.
#
# ATTENZIONE ORDINE (bug reale trovato in sessione con l'individuo singolo, "tutto verde alla
# partita nuova" — la classe di bug NON esiste più con source_positions, vedi sotto, ma il
# principio resta): questo metodo legge SEMPRE source_positions così com'è in questo momento — chi
# chiama (GameScene._activate_live_cell) deve quindi aver già passato le posizioni vere tramite
# update_visibility() PRIMA del primo refresh vegetazione di una cella appena attivata, non un
# placeholder. Con lo Step 4 questo è garantito per costruzione (update_visibility() viene chiamato
# subito dopo setup(), sempre con le posizioni reali — non esiste più un binding "vuoto/proxy"
# intermedio come nel vecchio meccanismo a singolo individuo).
# INSIEME VISIBILE PER AGGIUNTA (2026-10-04, richiesta utente): l'ultimo insieme calcolato si conserva e, se
# `allow_incremental`, si aggiorna con le sole microcelle entrate in vista dall'ultima volta (get_newly_visible_since —
# dentro la stessa epoca l'insieme può solo crescere, e cresce esattamente di quelle). Ricalcolo completo con
# compute_visible_positions se: allow_incremental false, nessun insieme conservato, giorno diverso da quello del
# calcolo conservato, elenco non utilizzabile (epoca cambiata: cambio di giorno, pavimento delle zone di lavoro,
# visibilità degli edifici, cella senza memoria). Il Dictionary restituito è quello conservato: le aggiunte successive
# lo aggiornano sul posto (chi lo tiene, GameScene in LiveMacroCell.last_visible_positions, vede sempre l'ultimo).
# last_visible_set_mode descrive l'ultimo calcolo, per il log.
var _cached_visible_positions: Variant = null
var _cached_visible_day: int = -1
var _cached_visible_epoch: int = -1
var _cached_visible_version: int = -1
var last_visible_set_mode: String = ""


# Dal 2026-10-24 (progetto B fase 3) anche tra un giorno e l'altro: l'elenco porta pure le celle uscite per scadenza, che
# si tolgono. Serve solo che il renderer abbia già ricevuto il giorno corrente (is_visibility_day_current).
func compute_visible_positions_cached(current_absolute_day: int, allow_incremental: bool) -> Dictionary:
	if allow_incremental and _cached_visible_positions != null and is_visibility_day_current(current_absolute_day):
		var changes: Variant = get_visible_changes_since(_cached_visible_epoch, _cached_visible_version)
		if changes != null:
			var cached: Dictionary = _cached_visible_positions
			for pos in changes["entered"]:
				cached[pos] = true
			for pos in changes["exited"]:
				cached.erase(pos)
			_cached_visible_version = visible_set_version
			_cached_visible_day = current_absolute_day
			last_visible_set_mode = "aggiunta (+%d, -%d)" % [(changes["entered"] as Array).size(), (changes["exited"] as Array).size()]
			if DebugLogging.CHECK_FOG_VISIBLE_SET:
				_check_cached_visible_set(current_absolute_day)
			return cached
	var visible := compute_visible_positions(current_absolute_day)
	_cached_visible_positions = visible
	_cached_visible_day = current_absolute_day
	_cached_visible_epoch = _newly_visible_epoch
	_cached_visible_version = visible_set_version
	last_visible_set_mode = "ricalcolato"
	return visible


# Controllo di debug (DebugLogging.CHECK_FOG_VISIBLE_SET): l'insieme aggiornato per aggiunta deve essere uguale al calcolo
# completo; altrimenti avviso [FOG VISIBLE SET] con quante celle mancano e quante sono in più.
func _check_cached_visible_set(current_absolute_day: int) -> void:
	var full := compute_visible_positions(current_absolute_day)
	var cached: Dictionary = _cached_visible_positions
	var missing := 0
	for pos in full:
		if not cached.has(pos):
			missing += 1
	var extra := 0
	for pos in cached:
		if not full.has(pos):
			extra += 1
	if missing > 0 or extra > 0:
		push_warning("[FOG VISIBLE SET] insieme per aggiunta diverso dal calcolo completo: mancanti %d, in più %d (completo %d)" % [missing, extra, full.size()])


# Solo le microcelle che possono entrarci (2026-10-19, scatti al movimento: ~18 ms a scorrere tutte le 10.000): quelle in
# raggio e quelle in memoria. Una microcella mai vista non è né fresca né pavimento (FogOfWarMemory._is_floor vuole
# last_seen_by_position), quindi lo stesso insieme di is_resource_fresh su tutta la griglia.
func compute_visible_positions(current_absolute_day: int) -> Dictionary:
	var visible: Dictionary = {}
	for positions in [_source_visible_positions, _building_visible_positions]:
		for pos in positions:
			if pos.x >= 0 and pos.y >= 0 and pos.x < World.WIDTH and pos.y < World.HEIGHT:
				visible[pos] = true
	if fog_of_war_memory != null:
		var last_seen: Dictionary = fog_of_war_memory.last_seen_by_position
		var floor_positions: Dictionary = fog_of_war_memory.floor_positions
		for pos in last_seen:
			if visible.has(pos) or pos.x < 0 or pos.y < 0 or pos.x >= World.WIDTH or pos.y >= World.HEIGHT:
				continue
			if current_absolute_day - int(last_seen[pos]) <= resource_memory_days or floor_positions.has(pos):
				visible[pos] = true
	return visible


# Texture della nebbia (100x100, un pixel per microcella, alfa = velo: 0 in vista, 0,1 dettaglio fresco, 0,25 risorse
# fresche, 0,5 solo terreno ricordato, 1 mai vista o dimenticata). La legge la vista 3D (GameStateReader), mai la scrive.
func get_fog_texture() -> ImageTexture:
	return _fog_texture


# Velo di una microcella (alfa della stessa immagine, vedi get_fog_texture): 1 = nero pieno. Per la vista 3D, che non
# crea gli oggetti che il 2D coprirebbe col nero (rocce). Fuori dalla cella: 1.
func get_fog_alpha(pos: Vector2i) -> float:
	if _fog_image == null or pos.x < 0 or pos.y < 0 or pos.x >= World.WIDTH or pos.y >= World.HEIGHT:
		return 1.0
	return _fog_image.get_pixel(pos.x, pos.y).a


# Per la vista 3D (2026-11-21): col 2D nascosto Godot non chiama _draw(), quindi la texture non si aggiornerebbe più.
# Stesso lavoro di _draw() (_flush_fog_image), solo se c'è qualcosa da riscrivere; gli hint della vegetazione restano a
# _draw(), che girerà quando il 2D torna visibile. Il primo giro di un renderer appena creato si rimanda di un turno come
# in _draw() (_first_draw_deferred), per non disegnare prima che update_visibility abbia le posizioni vere.
func update_fog_texture() -> void:
	if _first_draw_deferred:
		_first_draw_deferred = false
		return
	if not _full_flush_pending and _dirty_positions.is_empty():
		return
	_flush_fog_image()


func _draw() -> void:
	# Guardia "rimanda il primo flush di UN turno" (2026-09-18, richiesta utente — bugfix GENERALE:
	# "renderer creato con posizioni non aggiornate", il fix di ieri in GameScene.
	# _attempt_macro_cell_transition copriva solo quel punto, non _update_live_neighbor né futuri
	# altri chiamanti). Il primissimo _draw() di un'istanza appena creata girerebbe con
	# _source_visible_positions/_building_visible_positions ancora ai default (vuoti, mai
	# aggiornati da un update_visibility() vero) SE quel _draw() capita PRIMA che il ciclo
	# periodico di GameScene._process abbia già chiamato update_visibility() con le posizioni
	# DEFINITIVE di questo stesso frame per tutti gli individui — dipende dall'ordine relativo tra
	# "chi crea questa istanza" e "il loop periodico" nello stesso frame, un ordine che NON
	# vogliamo dover garantire caso per caso ad ogni chiamante presente e futuro.
	#
	# CORREZIONE (stesso giorno, richiesta utente — "col gioco in pausa il fog non si disegna
	# finché non premo play"): la prima versione confrontava Engine.get_process_frames() col frame
	# di creazione, ma quel contatore NON avanza a gioco fermo (SceneTree.paused), quindi il rinvio
	# non si risolveva mai. call_deferred("queue_redraw") NON dipende da SceneTree.paused — gira
	# comunque una volta per iterazione del motore — quindi risolve il rinvio anche in pausa, senza
	# perdere la garanzia "mai il flush nello stesso istante di creazione": _first_draw_deferred si
	# consuma UNA sola volta (mai per i redraw successivi, es. cambio giorno/movimento), _full_
	# flush_pending resta true (non consumato qui), quindi il turno differito farà comunque il
	# flush pieno regolare. Nessun impatto visivo oltre un singolo frame di texture vuota/
	# trasparente (Image.create_empty, mai nera) invece del solito overlay.
	if _first_draw_deferred:
		_first_draw_deferred = false
		call_deferred("queue_redraw")
		return

	# TEMPORANEO (diagnostica Step 4 FoW multi-sorgente, vedi DebugLogging.SHOW_FOW_REDRAW_TIMING_
	# LOGS) — misura il costo reale del redraw ora che è guidato dal dirty-tracking (Step 3.3,
	# 2026-09-03) invece di una scansione piena delle 10.000 celle ad ogni giro.
	#
	# AGGIORNAMENTO Step 3.3: la vecchia ripartizione decisione/draw_calls (Step 3.1/3.2) non ha
	# più senso — il grosso del lavoro (mark_seen) non vive più dentro _draw() (vedi
	# update_visibility/set_building_visible_positions/_mark_seen_for_current_in_radius_positions),
	# e il costo per-cella residuo qui dentro è già proporzionale a quante celle sono DAVVERO
	# sporche, non più fisso a 10.000. Il numero comparabile ora è `celle_processate` (nuovo,
	# sotto): quante celle questo redraw ha effettivamente riscritto — durante un movimento
	# continuo ci si aspettano poche decine di celle, non 10.000; su un cambio giorno o un refresh
	# vegetazione (_full_flush_pending) resta 10.000, per costruzione. `memoria` resta
	# _memory_lookup_usec, ora un accumulatore di ISTANZA (vedi campo sopra) che copre anche il
	# lavoro di mark_seen svolto FUORI da questa funzione dall'ultima stampa.
	var _draw_start_usec := Time.get_ticks_usec()

	# Contatore redraw/sec (vedi _redraw_count_this_second sopra) — incrementato qui, PRIMA di
	# qualunque early-out interno a questa funzione OLTRE a quello "creato in questo stesso frame"
	# appena sopra (che ritorna prima di arrivare qui apposta, per non contarlo come un redraw
	# reale): l'unico ALTRO early-out resta a monte in update_visibility().
	_redraw_count_this_second += 1
	var _now_msec := Time.get_ticks_msec()
	if _now_msec - _redraw_count_window_start_msec >= 1000:
		if DebugLogging.SHOW_FOW_REDRAW_TIMING_LOGS:
			print("[FOW REDRAW COUNT] %d redraw/sec" % _redraw_count_this_second)
		_redraw_count_this_second = 0
		_redraw_count_window_start_msec = _now_msec

	# Step 3.3 — il cuore del dirty-tracking: due percorsi mutuamente esclusivi.
	#   - _full_flush_pending (cambio giorno, e primo disegno di un renderer appena creato): riscrive tutta
	#     l'immagine — dal 2026-10-04 velo pieno in un colpo e _flush_position solo sulle microcelle in memoria o
	#     in raggio (_flush_all_seen_positions), stesso risultato.
	#   - altrimenti: itera SOLO _dirty_positions (il delta in-raggio calcolato da
	#     _update_in_radius_dirty_delta, più le eventuali posizioni potate da mark_positions_dirty)
	#     — il caso comune durante un movimento continuo, quello che questo passo rende economico.
	# _flush_position() sotto contiene la logica per-cella condivisa da entrambi i percorsi
	# (trasparente se in-raggio, altrimenti cache hit/miss sul cascade dei tre tier) — UNA sola
	# definizione, mai duplicata tra i due rami.
	var _cells_processed := _flush_fog_image()
	# Gate sul dirty-flag (2026-09-17, richiesta utente — bugfix DXGI_ERROR_DEVICE_REMOVED su Intel
	# UHD): PRIMA questa chiamata era incondizionata, quindi girava ad ogni singolo _draw() del
	# padre — cioè ad ogni frame di movimento (vedi update_visibility). Fix (A): niente rebuild/
	# redraw se nulla è cambiato. Fix (C): quando serve, _rebuild_hint_multimesh() ricostruisce le
	# istanze (vedi sotto) e il layer hint le disegna con UNA sola draw_multimesh() in
	# _on_hint_layer_draw, non più migliaia di draw_circle() indipendenti (causa reale
	# dell'E_OUTOFMEMORY su command_buffer_end). Azzerato SOLO qui, dopo aver inoltrato il redraw —
	# vedi _hint_layer_dirty per dove viene marcato true.
	if _hint_layer_dirty:
		_rebuild_hint_multimesh()
		_hint_layer.queue_redraw()
		_hint_layer_dirty = false

	if DebugLogging.SHOW_FOW_REDRAW_TIMING_LOGS:
		var elapsed_ms: float = (Time.get_ticks_usec() - _draw_start_usec) / 1000.0
		print("[FOW REDRAW TIMING] totale=%.1fms | celle_processate=%d | memoria=%.1fms | sorgenti=%d" % [
			elapsed_ms, _cells_processed, _memory_lookup_usec / 1000.0, source_positions.size()
		])
		# Resettato QUI (non più a inizio funzione, vedi campo _memory_lookup_usec sopra): questa
		# stampa deve riflettere il lavoro svolto dall'ultima stampa, ovunque sia avvenuto
		# (update_visibility/set_building_visible_positions incluse), non solo dentro _draw().
		_memory_lookup_usec = 0


# Ricolora le microcelle cambiate (o tutte, col flush pieno) e carica la texture: il cuore di _draw(), tenuto a parte
# (2026-11-21, vista 3D) perché la vista 3D lo chiama col 2D nascosto (update_fog_texture), quando _draw() non gira.
# Restituisce quante microcelle ha riscritto.
func _flush_fog_image() -> int:
	var _cells_processed := 0
	# PASSO B RIMANDATO (2026-10-04, richiesta utente). Oggi a ogni cambio di giorno questo flush ripassa tutte le
	# microcelle viste almeno una volta (passo A, _flush_all_seen_positions), anche se quasi tutte restano nello stesso
	# livello di velo. Passo successivo: aggiornare solo quelle che in quel giorno superano una soglia di freschezza
	# (ultima visita esattamente detail/resource/terrain_memory_days + 1 giorni fa, per ogni giorno trascorso), tramite un
	# indice inverso in FogOfWarMemory (giorno dell'ultima visita -> posizioni), aggiornato in mark_seen (solo quando il
	# giorno cambia davvero), in prune_stale e al caricamento; al posto di svuotare _cell_color_cache e del flush pieno,
	# quelle microcelle andrebbero in _dirty_positions. Da fare quando le microcelle elaborate al cambio di giorno
	# (celle_processate di [FOW REDRAW TIMING]) superano circa 6.000-7.000, o se torna lo scatto a ogni giorno. Alla prima
	# implementazione serve una verifica temporanea che confronti il risultato con il flush completo (stesso colore per
	# ogni microcella) prima di togliere quest'ultimo.
	if _full_flush_pending:
		# DEBUG TEMPORANEO [FOW DIAG] — rimuovere (requisito 2: "ad ogni flush pieno... macrocella
		# del renderer, numero di sorgenti ricevute e le prime 3 posizioni tradotte, più la
		# posizione grezza e home_macro_coords degli individui corrispondenti"). PRIMA del loop
		# (non dopo): se il flush pieno stesso è quello che sta per dipingere tutto nero, vogliamo
		# comunque il log anche se qualcosa a valle dovesse interrompere l'esecuzione.
		if DebugLogging.ENABLED and DebugLogging.SHOW_FOW_DIAG_LOGS:
			var _preview_count: int = mini(3, source_positions.size())
			for _i in range(_preview_count):
				var _ctx: Dictionary = _debug_source_context[_i] if _i < _debug_source_context.size() else {}
				var _individual_label: String = "?"
				if not _ctx.is_empty():
					_individual_label = "%s#%s" % [_ctx.get("name", "?"), str(_ctx.get("id", "?"))]
				print("[FOW DIAG] FLUSH PIENO macrocella=%s | sorgenti=%d | tradotta[%d]=%s | individuo=%s posizione_grezza=%s home_macro_coords=%s" % [
					str(_debug_macro_coords), source_positions.size(), _i, str(source_positions[_i]),
					_individual_label, str(_ctx.get("position", "?")), str(_ctx.get("home_macro_coords", "?"))
				])
			if source_positions.is_empty():
				print("[FOW DIAG] FLUSH PIENO macrocella=%s | sorgenti=0 (nessuna sorgente ricevuta — sospetto candidato per il nero)" % str(_debug_macro_coords))
		_cells_processed = _flush_all_seen_positions()
		_full_flush_pending = false
	else:
		for pos in _dirty_positions:
			_flush_position(pos)
			_cells_processed += 1
	_dirty_positions.clear()

	_fog_texture.update(_fog_image)
	return _cells_processed


# Flush pieno senza ripassare le 10.000 microcelle (2026-10-04, richiesta utente — passo A): una microcella fuori raggio
# senza voce in last_seen_by_position esce da _flush_position sempre col velo pieno (detail/resource/terrain falliscono
# tutti, il pavimento conta solo se già vista, vedi FogOfWarMemory._is_floor), quindi l'immagine si riempie di
# OVERLAY_COLOR in un colpo solo (Image.fill, nativo) e _flush_position gira solo sulle microcelle in memoria e su quelle
# nel raggio di pipottini ed edifici. Le microcelle non più in memoria escono da _frozen_tier_positions (prima ci
# pensava il ricalcolo del colore) e dalla cache dei colori, così un loro ricalcolo successivo riparte da zero. Senza
# memoria (difensivo): velo pieno ovunque tranne il raggio, come _flush_position. Ritorna le microcelle passate.
func _flush_all_seen_positions() -> int:
	_fog_image.fill(OVERLAY_COLOR)
	var last_seen: Dictionary = fog_of_war_memory.last_seen_by_position if fog_of_war_memory != null else {}
	var unseen_frozen: Array[Vector2i] = []
	for pos in _frozen_tier_positions:
		if not last_seen.has(pos):
			unseen_frozen.append(pos)
	for pos in unseen_frozen:
		_frozen_tier_positions.erase(pos)
		_cell_color_cache.erase(pos)
	if not unseen_frozen.is_empty():
		_hint_layer_dirty = true
	var processed := 0
	for pos in last_seen:
		_flush_position(pos)
		processed += 1
	for pos in _source_visible_positions:
		if not last_seen.has(pos):
			_flush_position(pos)
			processed += 1
	for pos in _building_visible_positions:
		if not last_seen.has(pos) and not _source_visible_positions.has(pos):
			_flush_position(pos)
			processed += 1
	return processed


# Step 3.3 — logica per-cella condivisa dai due percorsi di _draw() sopra (flush pieno o solo
# dirty): decide il pixel corretto per `pos` e lo scrive in _fog_image. Mantiene
# _frozen_tier_positions in sincrono ad ogni ricalcolo di colore (vedi campo sopra) — è l'UNICO
# punto, insieme a _mark_seen_and_invalidate/mark_positions_dirty, che lo scrive, così
# _on_hint_layer_draw può sempre fidarsi che rifletta il tier ATTUALE anche se questa cella non
# viene rivisitata per molti redraw successivi.
#
# AGGIORNAMENTO Step 3.4 (2026-09-03): non calcola più show_hint/_vegetation_presence qui dentro
# — quella decisione è ora interamente di _on_hint_layer_draw (calcolo LIVE, vedi lì), questa
# funzione si occupa solo del colore/tier, mai di vegetazione.
func _flush_position(pos: Vector2i) -> void:
	# In-raggio: trasparente esplicito (vedi TRANSPARENT_COLOR sopra), nessun lookup di memoria —
	# lo stato "live" non passa mai dalla cache/dai tre tier. Una cella in-raggio non arriva mai
	# qui a tier FROZEN in _frozen_tier_positions: _mark_seen_and_invalidate lo rimuove sempre nel
	# momento stesso in cui la cella entra in raggio (vedi lì), quindi nessuna pulizia serve qui.
	if _source_visible_positions.has(pos) or _building_visible_positions.has(pos):
		_fog_image.set_pixel(pos.x, pos.y, TRANSPARENT_COLOR)
		return

	if fog_of_war_memory == null:
		# Nessuna memoria configurata (difensivo, non dovrebbe succedere in pratica): stesso
		# comportamento dello Step 0 — nero pieno (il ramo in-raggio è già coperto sopra).
		_fog_image.set_pixel(pos.x, pos.y, OVERLAY_COLOR)
		return

	# Cache tier/colore (vedi _cell_color_cache sopra) — hit: salta TUTTI e 3 i lookup su
	# FogOfWarMemory, riusa il colore calcolato l'ultima volta (nessun bisogno di ritoccare
	# _frozen_tier_positions: se il colore non è cambiato dall'ultima scrittura, l'appartenenza al
	# tier è già corretta). Miss: calcola come prima (detail -> resource -> terrain -> nero pieno,
	# in cascata, mai più controlli del necessario) e scrive il risultato in cache PLUS
	# _frozen_tier_positions per il prossimo giro.
	var color: Color
	if _cell_color_cache.has(pos):
		color = _cell_color_cache[pos]
	else:
		var _mem_start := Time.get_ticks_usec()
		if fog_of_war_memory.is_detail_fresh(pos, _current_absolute_day, detail_memory_days):
			color = Color(0, 0, 0, recent_overlay_alpha)
		elif fog_of_war_memory.is_resource_fresh(pos, _current_absolute_day, resource_memory_days):
			color = LIGHT_OVERLAY_COLOR
		elif fog_of_war_memory.is_terrain_fresh(pos, _current_absolute_day, terrain_memory_days):
			# true solo nel tier "risorse scadute ma terreno ancora fresco" (60-180gg coi valori
			# reali di FogOfWarRules — vedi _draw_stale_vegetation_hint/_on_hint_layer_draw: è il
			# gradino giusto per mostrare "c'era vegetazione ma non la ricordo più con
			# precisione", non il tier sopra (LIGHT_OVERLAY_COLOR, risorse ANCORA fresche — lì la
			# vegetazione vera resta visibile per intero sotto un velo leggero, nessuna sfocatura
			# necessaria).
			color = FROZEN_OVERLAY_COLOR
		else:
			color = OVERLAY_COLOR
		_memory_lookup_usec += Time.get_ticks_usec() - _mem_start
		_cell_color_cache[pos] = color
		# Membership PERSISTENTE del TIER (vedi _frozen_tier_positions sopra) — sincronizzata in
		# ENTRAMBE le direzioni SOLO qui, dove il colore viene effettivamente ricalcolato (un hit
		# di cache non cambia il colore, quindi non cambia nemmeno l'appartenenza al tier).
		if color == FROZEN_OVERLAY_COLOR:
			_frozen_tier_positions[pos] = true
		else:
			_frozen_tier_positions.erase(pos)
		# Questo ramo gira SOLO su cache-miss, già limitato a poche celle per frame dal dirty-
		# tracking a monte (_dirty_positions/full flush, mai tutte le 10.000 celle senza motivo) —
		# a differenza di _mark_seen_and_invalidate (chiamato ogni frame per ogni posizione in
		# raggio), qui marcare il flag senza controllare se il valore è "davvero" cambiato resta
		# economico: un ricalcolo di tier per una posizione non ancora cachata è già di per sé
		# l'evento che può alterare gli hint (2026-09-17, richiesta utente — bugfix DXGI_ERROR_
		# DEVICE_REMOVED, vedi _hint_layer_dirty).
		_hint_layer_dirty = true

	_fog_image.set_pixel(pos.x, pos.y, color)


# Handler del segnale `draw` di _hint_layer (vedi campo sopra).
#
# AGGIORNAMENTO fix (C) (2026-09-17, richiesta utente — bugfix E_OUTOFMEMORY su command_buffer_
# end, Intel UHD integrata): non ricalcola/ridisegna più nulla qui — il contenuto (_hint_multimesh)
# è già pronto, ricostruito da _rebuild_hint_multimesh() SOLO quando _hint_layer_dirty era true
# (vedi _draw()/set_vegetation_presence). Questo handler si limita a UNA sola draw_multimesh(),
# indipendentemente da quante istanze contiene — invece delle migliaia di draw_circle()
# indipendenti di prima (ciascuna un comando separato nel command buffer, la causa reale
# dell'errore: non la frequenza dei redraw, già risolta dal fix A, ma il VOLUME per singolo
# redraw).
func _on_hint_layer_draw() -> void:
	if _hint_multimesh != null and _hint_multimesh.instance_count > 0:
		_hint_layer.draw_multimesh(_hint_multimesh, null)

	# Contatore diagnostico TEMPORANEO [FOW HINT COUNT] (2026-09-17, richiesta utente — vedi
	# DebugLogging.SHOW_FOW_HINT_REDRAW_LOGS) — STESSO idioma per-secondo di _redraw_count_this_
	# second in _draw(). AGGIORNATO dopo il fix (C) (richiesta esplicita utente — "conta le
	# primitive effettivamente emesse dopo l'accorpamento, non più i draw_circle logici"): non
	# somma più un conteggio "1+accent_count" per chiamata come prima dell'accorpamento — legge
	# direttamente _hint_multimesh.instance_count (quante istanze-cerchio la GPU disegna, il
	# numero comparabile 1:1 col vecchio "draw_circle/sec") e i triangoli GPU reali
	# (instance_count × HINT_CIRCLE_SEGMENTS, il vero conteggio di primitive), per confrontare
	# prima/dopo quanto è cambiato il volume per redraw a parità di draw call (sempre 1, ora).
	if DebugLogging.SHOW_FOW_HINT_REDRAW_LOGS:
		var _instances_this_call: int = _hint_multimesh.instance_count if _hint_multimesh != null else 0
		_hint_draws_this_second += 1
		_hint_instances_this_second += _instances_this_call
		_hint_triangles_this_second += _instances_this_call * HINT_CIRCLE_SEGMENTS
		var _now_msec := Time.get_ticks_msec()
		if _now_msec - _hint_count_window_start_msec >= 1000:
			print("[FOW HINT COUNT] %d _on_hint_layer_draw/sec (1 draw_multimesh ciascuno) | %d istanze-cerchio/sec | %d triangoli/sec" % [
				_hint_draws_this_second, _hint_instances_this_second, _hint_triangles_this_second
			])
			_hint_draws_this_second = 0
			_hint_instances_this_second = 0
			_hint_triangles_this_second = 0
			_hint_count_window_start_msec = _now_msec


# Ricostruisce _hint_multimesh dalle posizioni ATTUALI di _frozen_tier_positions ∩
# _vegetation_presence (2026-09-17, richiesta utente — fix C) — chiamata SOLO da _draw() (quando
# _hint_layer_dirty) e da set_vegetation_presence (trigger diretto, vedi lì), mai da
# _on_hint_layer_draw: il redraw vero e proprio (draw_multimesh) e la ricostruzione delle istanze
# sono ora due passi separati, esattamente come MicroCellRenderer separa _rebuild_*_multimeshes()
# dalle chiamate draw_multimesh() dentro _draw(). Ogni posizione contribuisce 1 macchia principale
# + 1-2 accenti (vedi _get_hint_transforms_for_position, cache-aware — fix B), concatenati in
# un'unica Array[Transform2D] applicata al MultiMesh in un solo giro (stesso schema di
# MicroCellRenderer._apply_transforms).
func _rebuild_hint_multimesh() -> void:
	var transforms: Array[Transform2D] = []
	for pos in _frozen_tier_positions:
		if _vegetation_presence.has(pos):
			transforms.append_array(_get_hint_transforms_for_position(pos))

	_hint_multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		_hint_multimesh.set_instance_transform_2d(i, transforms[i])


# Cache per posizione (2026-09-17, richiesta utente — fix B): _compute_hint_transforms è pura
# funzione di `pos` (nessun rng), quindi la stessa posizione produce sempre la stessa geometria —
# calcolarla una sola volta e riusarla per il resto della sessione, invece di rifare hash/lerp/
# trig ad ogni rebuild come faceva il vecchio _draw_stale_vegetation_hint (rimosso).
func _get_hint_transforms_for_position(pos: Vector2i) -> Array:
	if _hint_transform_cache.has(pos):
		return _hint_transform_cache[pos]
	var transforms := _compute_hint_transforms(pos)
	_hint_transform_cache[pos] = transforms
	return transforms


# Macchia grande e coprente (quasi tutta la cella) + 1-2 accenti più piccoli ai bordi per rompere
# il contorno perfettamente tondo — deterministico (hash di pos, nessun rng), MAI legato a
# sottotipo/età/identità reale di un individuo: a differenza di MicroCellRenderer, questo nodo non
# sa (e non deve sapere) QUALE pianta ci sia, solo che ce n'è "più o meno una", disegnata alla
# bell'e meglio. Sopra FROZEN_OVERLAY_COLOR (ora sulla texture persistente di _fog_sprite, non più
# disegnato da questo stesso metodo).
#
# STESSA identica formula del vecchio _draw_stale_vegetation_hint (rimosso, fix C/2026-09-17):
# produce Transform2D (origine = centro assoluto + offset, scala = raggio) invece di chiamare
# draw_circle() direttamente — il cerchio unitario (raggio 1) è già baked in _hint_circle_mesh,
# scalarlo per istanza riproduce esattamente draw_circle(center, radius, color). static perché pura:
# nessuna dipendenza da stato di istanza oltre a CELL_SIZE (const).
static func _compute_hint_transforms(pos: Vector2i) -> Array:
	var center := Vector2(pos.x * CELL_SIZE, pos.y * CELL_SIZE) + Vector2(CELL_SIZE / 2.0, CELL_SIZE / 2.0)
	var seed: int = hash(pos * 13 + Vector2i(41, 7))

	var main_offset := Vector2(
		lerp(-1.5, 1.5, float(hash(seed) % 1000) / 1000.0),
		lerp(-1.5, 1.5, float(hash(seed * 3 + 1) % 1000) / 1000.0)
	)
	var main_radius: float = lerp(4.2, 5.4, float(hash(seed * 7 + 2) % 1000) / 1000.0)
	var main_transform := Transform2D(0, Vector2.ZERO).scaled(Vector2(main_radius, main_radius))
	main_transform.origin = center + main_offset

	var transforms: Array[Transform2D] = [main_transform]

	var accent_count: int = 1 + (seed % 2) # 1 o 2 accenti
	for i in range(accent_count):
		var salt: int = seed + i * 97
		var angle: float = (float(hash(salt) % 1000) / 1000.0) * TAU
		var distance: float = lerp(2.5, 4.0, float(hash(salt * 5 + 3) % 1000) / 1000.0)
		var accent_radius: float = lerp(1.8, 2.8, float(hash(salt * 9 + 7) % 1000) / 1000.0)
		var accent_transform := Transform2D(0, Vector2.ZERO).scaled(Vector2(accent_radius, accent_radius))
		accent_transform.origin = center + Vector2(cos(angle), sin(angle)) * distance
		transforms.append(accent_transform)

	return transforms


# Cerchio unitario (raggio 1, centrato all'origine, colore baked via SurfaceTool) — mirror di
# MicroCellRenderer._build_circle_mesh/_build_fan_mesh (2026-09-17, richiesta utente — fix C: "usa
# la via già collaudata nel progetto per lo stesso problema"), duplicato qui apposta invece di
# condiviso tra le due classi — stesso principio "nessuna classe condivisa tra usi diversi" già
# seguito ovunque nel progetto. Colore fisso baked nella mesh (mai use_colors sul MultiMesh: ogni
# hint ha sempre e solo STALE_VEGETATION_BLOB_COLOR, nessuna variazione per istanza).
const HINT_CIRCLE_SEGMENTS: int = 12

static func _build_hint_circle_mesh() -> ArrayMesh:
	var points := PackedVector2Array()
	for i in range(HINT_CIRCLE_SEGMENTS):
		var angle: float = (float(i) / float(HINT_CIRCLE_SEGMENTS)) * TAU
		points.append(Vector2(cos(angle), sin(angle)))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(STALE_VEGETATION_BLOB_COLOR)
	var center := Vector3.ZERO
	for i in range(HINT_CIRCLE_SEGMENTS):
		var a := Vector3(points[i].x, points[i].y, 0.0)
		var b := Vector3(points[(i + 1) % HINT_CIRCLE_SEGMENTS].x, points[(i + 1) % HINT_CIRCLE_SEGMENTS].y, 0.0)
		st.add_vertex(center)
		st.add_vertex(a)
		st.add_vertex(b)

	return st.commit()
