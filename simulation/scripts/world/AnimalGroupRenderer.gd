class_name AnimalGroupRenderer
extends Node2D

# Nodo generico e riusabile: un'istanza per specie animale. Non contiene alcuna logica
# specifica di una specie nel movimento — tutti i parametri comportamentali arrivano via
# configure(), chiamato una volta dal nodo che lo istanzia (oggi MacroCellScene, per "rabbit" e
# "deer"). La FORMA di ogni specie invece non è parametrica dentro questa classe: il chiamante
# costruisce la ArrayMesh con la funzione statica dedicata alla specie (build_rabbit_mesh,
# build_deer_mesh, ...) e la passa già pronta in configure() — vedi commento lì. Disegna i
# gruppi tramite un singolo MultiMeshInstance2D che si aggiorna e ridisegna da solo ogni frame
# quando cambiano le trasformazioni istanza — a differenza di MicroCellRenderer, qui NON si usa
# _draw()/queue_redraw(): un redraw manuale a ogni frame rifarebbe inutilmente anche i buffer
# statici (erba, pietre, alberi) di tutta la cella.

# =====================================================================================================
# TARATURA DEL COMPORTAMENTO: disagio e fuga (2026-09-26, richiesta utente — vedi la sezione "Disagio e
# fuga" più sotto per il funzionamento). I raggi sono per specie, in AnimalRules (discomfort_radius,
# flee_radius, building_avoidance_radius); qui solo intensità, curva e tempi, uguali per tutte le specie.
# =====================================================================================================

# Ogni quanti secondi REALI ogni renderer ricalcola chi è a disagio.
const BEHAVIOR_CHECK_INTERVAL_SEC: float = 1.0

# Curva dell'intensità con la distanza: intensità = (1 - distanza/raggio) ^ AVOID_CURVE_EXPONENT, da 0 al
# bordo del raggio a 1 a contatto. 1 = lineare; 2 = a metà raggio vale 0.25; 3 = a metà raggio 0.125. Più
# è alto, più al bordo del raggio il movimento resta casuale e la tendenza diventa netta solo da vicino.
# 3 (2026-09-26, taratura: da 2): spinta quasi nulla per gran parte del raggio, cresce negli ultimi metri.
const AVOID_CURVE_EXPONENT: float = 3.0

# Quanto ogni balzo piega la direzione verso "via dall'umano": frazione della rotazione (slerp) applicata
# all'inizio di ogni balzo, moltiplicata per l'intensità. 0.20 con intensità 1 (a contatto) = un quinto
# della strada verso la direzione di allontanamento a ogni balzo; al bordo del raggio l'intensità è ~0 e
# la direzione resta quella casuale di sempre. È il DEFAULT: ogni specie può dichiarare la propria
# reattività in AnimalRules.avoidance_strength, che ha la precedenza (2026-09-26, taratura: da 0.35).
const AVOID_BIAS_PER_HOP: float = 0.20

# Spinta sui centri dei gruppetti (che si muovono in continuo, senza pause): rotazione per giorno di gioco
# × intensità, applicata a ogni frame. Tenuta bassa: il gruppetto si sposta con calma invece di
# trascinare tutti gli animali in linea retta. 0 = centri esclusi dal disagio.
const CLUSTER_AVOID_STEER_RATE: float = 3.0

# Distanza dei CENTRI dei gruppetti dagli edifici (2026-10-02, richiesta utente — animali troppo vicini al villaggio):
# zona da evitare = entro building_avoidance_radius della specie × questo moltiplicatore dal centro di un edificio
# completo, esclusi quelli di categoria MOVEMENT (sorgente "cluster_buildings" di disturbance_source). Un centro nasce
# fuori dalla zona (_random_cluster_position) e, se ci si trova dentro (edificio costruito dopo), viene spinto fuori a
# CLUSTER_BUILDING_PUSH_SPEED (_push_cluster_out_of_buildings). Gli individui seguono il loro centro col guinzaglio.
# 2026-11-14 (richiesta utente — prede grosse quasi mai nelle zone delle fosse): da 3 a 2, centri a 10 dagli edifici invece di 15.
const CLUSTER_BUILDING_AVOID_MULTIPLIER: float = 2.0
# Velocità della spinta fuori dalla zona, in microcelle per giorno di gioco (circa 3 volte il vagare dei centri).
const CLUSTER_BUILDING_PUSH_SPEED: float = 80.0

# Tentativi di estrazione di un punto fuori dalla zona per un nuovo centro.
const CLUSTER_SPAWN_MAX_ATTEMPTS: int = 20

# Durata della fuga in giorni di gioco: 0.2 = 1.6 s reali a 1x (coniglio: ~7.6 microcelle a hop_speed 38).
# 0.25 dal 2026-11-15 (era 0.1, richiesta utente — la fuga del cinghiale era un guizzo di 0.8 s): 2 s reali a 1x, una
# corsa che si vede; il cinghiale insieme passa da hop_speed 25 a 15 (~3.75 microcelle di fuga).
const FLEE_DURATION_DAYS: float = 0.25

# Ferito più lento (2026-10-31, richiesta utente): velocità del singolo × (MIN + (1 - MIN) × salute/salute massima),
# solo per lui, non per il suo gruppetto. 1.0 a salute piena, 0.75 a metà, verso WOUNDED_SPEED_MIN quasi morto.
const WOUNDED_SPEED_MIN: float = 0.5

# Comportamenti (2026-10-31, motore unico passo 7a, vedi AnimalVisualGroup.Behavior). Distanze in microcelle.
# GO_TO arrivato entro questa distanza dalla meta; CHASE fermo (a contatto) entro questa dal bersaglio.
const GO_TO_REACH_DISTANCE: float = 0.3
const CHASE_CONTACT_DISTANCE: float = 0.3
# STAND_AROUND: punto dell'anello raggiunto entro questa distanza; tentativi per trovarne uno su microcella libera;
# scarto casuale della direzione a ogni balzo (radianti), come il fiutare dei lupi in visita.
const STAND_REACH_DISTANCE: float = 0.3
const STAND_POINT_ATTEMPTS: int = 6
const STAND_HEADING_JITTER: float = 0.4
# Mandria che cambia cella (2026-11-01, passo 7c): entra solo per un tratto (microcelle dal bordo, zona larga
# WALK_IN_AREA_RADIUS) ed esce verso il bordo. Dal 2026-11-11 (richiesta utente: da tranquilli camminano, corrono solo in
# pericolo) entra ed esce al passo (hop_speed × walk_speed_fraction), non più di corsa (prima: ingresso a hop_speed,
# uscita al doppio). Partono scaglionati entro WALK_STAGGER_DAYS (fila, e i percorsi A* non cadono nello stesso
# fotogramma), sparsi di WALK_BORDER_SPREAD lungo il bordo. Dopo i giorni massimi (bloccati, o mai arrivati) la camminata
# finisce comunque: larghi abbastanza perché al passo, ~3 microcelle al giorno per le prede grosse, si arrivi.
# Attraversamento (2026-11-11, WildFaunaService.CROSSING_MAX_DAYS): i centri dei gruppetti piegano piano verso il lato
# d'uscita (herd_exit_side) mentre vagano; quando in media sono entro HERD_EXIT_MARGIN da quel bordo parte herd_exit_reached.
const HERD_HEADING_STEER_RATE: float = 2.0
const HERD_EXIT_MARGIN: float = 4.0
const WALK_IN_DEPTH_MIN: float = 15.0
const WALK_IN_DEPTH_MAX: float = 25.0
const WALK_IN_AREA_RADIUS: float = 8.0
const WALK_STAGGER_DAYS: float = 0.25
const WALK_BORDER_SPREAD: float = 4.0
const WALK_IN_MAX_DAYS: float = 15.0
const WALK_OUT_MAX_DAYS: float = 40.0
# Meta d'arrivo fuori dagli edifici: quanto può allontanarsi dal bordo la zona d'arrivo se quella normale è occupata
# (_walk_in_area_center); passo e direzioni della ricerca del punto libero più vicino (_out_of_building_zone).
const WALK_IN_DEPTH_FALLBACK: float = 80.0
const ZONE_EXIT_SEARCH_STEP: float = 2.0
const ZONE_EXIT_SEARCH_ANGLES: int = 12
# Reazioni agli edifici (vedi building_push): forza dell'attrazione, costante, e distanza entro cui si annulla.
const ATTRACTION_WEIGHT: float = 0.5
const ATTRACTION_STOP_DISTANCE: float = 2.0

const CELL_SIZE: int = 10 # stesso fattore pixel/microcella di MicroCellRenderer
const BODY_SEGMENTS: int = 16 # risoluzione del ventaglio del corpo, condivisa da tutte le specie
const TAIL_SEGMENTS: int = 8  # risoluzione del cerchietto della coda, condivisa da tutte le specie

# --- Sagoma RABBIT (build_rabbit_mesh) ---
# Il corpo non è un'ellisse simmetrica: il raggio Y viene scalato da un fattore che assottiglia
# il muso (+X, direzione di marcia) e allarga i fianchi (-X, posteriore) — per leggersi come un
# coniglio affusolato invece di un maialino.
const RABBIT_BODY_FRONT_WIDTH_RATIO: float = 0.55
const RABBIT_BODY_REAR_WIDTH_RATIO: float = 1.25
# Ancorate vicino al muso (+X, direzione di marcia): puntando in avanti-e-leggermente-fuori,
# le orecchie si estendono oltre la punta del muso in spazio libero (nessuna sagoma del corpo
# lì), quindi restano nettamente visibili senza bisogno di un ancoraggio laterale estremo —
# a differenza dei tentativi all'indietro (135°/150°/160° dall'asse di marcia), che finivano
# per leggersi come alette/ali ai lati o restare sepolti nel fianco largo del corpo.
const RABBIT_EAR_ANCHOR_RATIO: float = 0.75 # frazione di body_length a cui ancorare le orecchie
const RABBIT_EAR_ANCHOR_LATERAL_RATIO: float = 0.3 # frazione di body_width per lo scarto laterale: vicine tra loro, non allargate
# Angolo dall'asse di marcia locale +X, mirrorato ±side: piccolo (10°, era 20°: più dritte,
# meno divaricate — a 20° con orecchie sottili si leggevano come antenne) così le due orecchie
# restano quasi parallele all'asse di marcia invece di aprirsi a V.
const RABBIT_EAR_ANGLE_FROM_HEADING: float = 10.0 * PI / 180.0
# Coda: piccolo cerchio sul retro (-X), stesso colore uniforme del resto (vedi color in configure).
const RABBIT_TAIL_RADIUS: float = 0.85
const RABBIT_TAIL_ANCHOR_RATIO: float = 0.9 # frazione di body_length: leggermente arretrata rispetto alla punta posteriore, così risulta "attaccata"

# --- Sagoma DEER (build_deer_mesh) ---
# A differenza del coniglio, il corpo del cervo è quasi uniforme (poco affusolato: un animale
# allungato, non a goccia) — front/rear ratio vicini a 1 invece del forte contrasto 0.55/1.25
# del coniglio.
const DEER_BODY_FRONT_WIDTH_RATIO: float = 0.8
const DEER_BODY_REAR_WIDTH_RATIO: float = 1.05
# Orecchie piccole "all'erta" sopra la testa, angolate verso l'esterno/alto (~60° dall'asse di
# marcia) invece che protese in avanti come quelle del coniglio — più larghe tra loro
# (lateral_ratio maggiore) per leggersi come orecchie ritte, non come corna.
const DEER_EAR_ANCHOR_RATIO: float = 0.85
const DEER_EAR_ANCHOR_LATERAL_RATIO: float = 0.6
const DEER_EAR_ANGLE_FROM_HEADING: float = 60.0 * PI / 180.0
# Coda più piccola del coniglio (i cervi hanno una coda corta, non un batuffolo prominente).
const DEER_TAIL_RADIUS: float = 0.6
const DEER_TAIL_ANCHOR_RATIO: float = 0.92

# --- Sagoma BOAR (build_boar_mesh) ---
# Rapporto INVERTITO rispetto al coniglio: il cinghiale ha testa/spalle massicce che si
# assottigliano verso il posteriore (front_width > rear_width), non un corpo a goccia
# rear-heavy come rabbit — legge come un animale tozzo e squadrato davanti.
const BOAR_BODY_FRONT_WIDTH_RATIO: float = 1.3
const BOAR_BODY_REAR_WIDTH_RATIO: float = 0.7
# Orecchie piccole, ancorate vicino al muso come il coniglio ma molto più corte, angolate a
# metà strada tra le orecchie protese di rabbit e quelle ritte di deer.
const BOAR_EAR_ANCHOR_RATIO: float = 0.85
const BOAR_EAR_ANCHOR_LATERAL_RATIO: float = 0.5
const BOAR_EAR_ANGLE_FROM_HEADING: float = 45.0 * PI / 180.0
# Coda corta (più del cervo): un moncherino, non un batuffolo né una coda lunga.
const BOAR_TAIL_RADIUS: float = 0.45
const BOAR_TAIL_ANCHOR_RATIO: float = 0.95

# --- Sagoma TARPAN (build_tarpan_mesh) ---
# Corpo quasi uniforme come deer, leggermente più affusolato verso il muso (collo/testa più
# stretti del garrese) — front/rear ratio intermedio tra deer (0.8/1.05) e rabbit.
const TARPAN_BODY_FRONT_WIDTH_RATIO: float = 0.75
const TARPAN_BODY_REAR_WIDTH_RATIO: float = 1.0
# Orecchie piccole e ritte, più verticali di quelle "all'erta" di deer (angolo maggiore
# dall'asse di marcia) — lettura da equide, non da cervide.
const TARPAN_EAR_ANCHOR_RATIO: float = 0.88
const TARPAN_EAR_ANCHOR_LATERAL_RATIO: float = 0.55
const TARPAN_EAR_ANGLE_FROM_HEADING: float = 70.0 * PI / 180.0
# Coda ellittica allungata lungo l'asse del corpo (X) e stretta sull'asse trasversale (Y) —
# _get_silhouette_geometry/_build_mesh_from_geometry ora supportano due raggi distinti invece di
# un cerchio perfetto, usati per la prima volta qui.
const TARPAN_TAIL_RADIUS_X: float = 1.3
const TARPAN_TAIL_RADIUS_Y: float = 0.4
const TARPAN_TAIL_ANCHOR_RATIO: float = 1.0

# --- Sagoma WILD_DONKEY (build_wild_donkey_mesh) ---
# Stesso schema generale di tarpan (equide, corpo quasi uniforme) ma front/rear più vicini
# (0.8/1.0 contro 0.75/1.0 di tarpan) per leggersi "leggermente più tozzo" invece che filiforme.
const WILD_DONKEY_BODY_FRONT_WIDTH_RATIO: float = 0.8
const WILD_DONKEY_BODY_REAR_WIDTH_RATIO: float = 1.0
# Tratto distintivo reale dell'asino: orecchie molto più lunghe in proporzione al corpo di
# quelle di tarpan (vedi WILD_DONKEY_EAR_LENGTH sotto, ~0.35x body_length contro ~0.18x di
# tarpan) — anchor/lateral simili a tarpan (stessa lettura "equide ritto"), angolo leggermente
# meno verticale per lasciare più spazio visivo alla lunghezza extra senza leggersi come corna.
const WILD_DONKEY_EAR_ANCHOR_RATIO: float = 0.85
const WILD_DONKEY_EAR_ANCHOR_LATERAL_RATIO: float = 0.5
const WILD_DONKEY_EAR_ANGLE_FROM_HEADING: float = 65.0 * PI / 180.0
# Coda ellittica come tarpan (stesso meccanismo a due raggi indipendenti), scalata in giù per il
# corpo più piccolo.
const WILD_DONKEY_TAIL_RADIUS_X: float = 1.0
const WILD_DONKEY_TAIL_RADIUS_Y: float = 0.35
const WILD_DONKEY_TAIL_ANCHOR_RATIO: float = 1.0

# --- Sagoma AUROCHS (build_aurochs_mesh) ---
# A differenza di boar (front_width > rear_width, spalle larghe/anche strette a goccia), un
# bovino deve leggersi con larghezza uniforme testa-coda: front/rear ratio UGUALI collassano
# _get_silhouette_geometry's width_scale (normalmente un lerp tra i due) a un valore costante per
# ogni angolo, quindi il corpo diventa un'ellisse simmetrica invece che una goccia asimmetrica —
# il massimo di "squadrato/uniforme" ottenibile in questa pipeline senza una nuova primitiva.
# Nota strutturale: i vertici a muso (angle=0) e coda (angle=PI) restano comunque punte
# geometriche vere in QUALUNQUE combinazione di ratio (lì sin(angle)=0 a prescindere) — un corpo
# davvero tronco a entrambe le estremità richiederebbe una formula diversa (es. capsula/
# superellisse), non solo questi due parametri.
const AUROCHS_BODY_FRONT_WIDTH_RATIO: float = 1.0
const AUROCHS_BODY_REAR_WIDTH_RATIO: float = 1.0
# Lo slot "orecchie" condiviso da tutte le specie viene qui riusato per le CORNA (nessun nuovo
# elemento geometrico nella pipeline generica _get_silhouette_geometry/_build_mesh_from_geometry
# — vedi commento in cima al file): ancorate vicino alla testa (anchor_ratio alto, come tarpan/
# boar) ma con base molto più ravvicinata (lateral_ratio basso, come rabbit) perché le corna
# nascono vicine sulla sommità del cranio, non ai lati della testa come vere orecchie. Angolo
# intermedio tra rabbit (protese in avanti) e boar (aperte a ventaglio) per leggersi come corna
# che puntano in avanti e leggermente verso l'esterno.
const AUROCHS_EAR_ANCHOR_RATIO: float = 0.92
const AUROCHS_EAR_ANCHOR_LATERAL_RATIO: float = 0.35
const AUROCHS_EAR_ANGLE_FROM_HEADING: float = 35.0 * PI / 180.0
# Coda corta come boar/deer (non il batuffolo di rabbit né l'ellisse allungata di tarpan).
const AUROCHS_TAIL_RADIUS: float = 0.55
const AUROCHS_TAIL_ANCHOR_RATIO: float = 0.95

# --- Sagoma MOUFLON (build_mouflon_mesh) ---
# Corpo compatto, taper mite (front/rear vicini, come deer, ma leggermente più massiccio in
# spalla per una lettura da ovino robusto invece che filiforme).
const MOUFLON_BODY_FRONT_WIDTH_RATIO: float = 0.9
const MOUFLON_BODY_REAR_WIDTH_RATIO: float = 1.0
# Come aurochs, lo slot "orecchie" è riusato per le CORNA (nessuna nuova geometria) — ma con
# angolo MOLTO più ampio dall'asse di marcia (140° contro i 35° di aurochs): un triangolo dritto
# non può disegnare la spirale reale del corno di muflone, ma angolandolo all'indietro e verso
# l'esterno invece che in avanti si ottiene una lettura "corno che curva indietro" nettamente
# distinguibile dalle corna dritte-in-avanti di aurochs, il compromesso più semplice compatibile
# con la pipeline esistente. Lunghezza proporzionalmente grande rispetto al corpo (vedi
# MOUFLON_EAR_LENGTH sotto, ~0.37x body_length) perché nel muflone reale le corna sono vistose
# rispetto alla taglia corporea ridotta. Base ravvicinata (lateral_ratio basso) come aurochs,
# stesso motivo: nascono vicine sulla sommità del cranio.
const MOUFLON_EAR_ANCHOR_RATIO: float = 0.9
const MOUFLON_EAR_ANCHOR_LATERAL_RATIO: float = 0.4
const MOUFLON_EAR_ANGLE_FROM_HEADING: float = 140.0 * PI / 180.0
# Coda corta e circolare come deer/boar (nessun bisogno dell'ellisse a due raggi di tarpan/
# wild_donkey, riservata agli equidi).
const MOUFLON_TAIL_RADIUS: float = 0.5
const MOUFLON_TAIL_ANCHOR_RATIO: float = 0.95

# --- Sagoma BEZOAR (build_bezoar_mesh) ---
# Stesso archetipo corporeo di mouflon (compatto, taper mite front/rear) — le due specie
# condividono la stessa nicchia ecologica (ungulati montani di taglia simile), quindi la stessa
# forma di base ha senso; a differenziarle sono soprattutto dimensioni assolute (vedi
# BEZOAR_BODY_LENGTH/WIDTH sotto) e corna.
const BEZOAR_BODY_FRONT_WIDTH_RATIO: float = 0.9
const BEZOAR_BODY_REAR_WIDTH_RATIO: float = 1.0
# Corna riusando lo slot "orecchie" come già per aurochs/mouflon, ma qui l'angolo è vicino ai 90°
# (quasi perpendicolare all'asse di marcia) invece che nettamente in avanti (aurochs, 35°) o
# all'indietro (mouflon, 140°) — la lettura più vicina a "dritto/verticale" ottenibile in una
# vista dall'alto puramente 2D, dove non esiste un vero asse verticale da inclinare: qui "dritte"
# si traduce nell'assenza di uno sweep marcato in una direzione o nell'altra, a differenza dello
# sweep pronunciato delle altre due specie. Più lunghe e più sottili di quelle di mouflon (vedi
# BEZOAR_EAR_LENGTH/WIDTH sotto) per leggersi come lame a sciabola invece che corna ricurve tozze.
const BEZOAR_EAR_ANCHOR_RATIO: float = 0.88
const BEZOAR_EAR_ANCHOR_LATERAL_RATIO: float = 0.38
const BEZOAR_EAR_ANGLE_FROM_HEADING: float = 95.0 * PI / 180.0
# Coda corta e circolare come mouflon, leggermente più piccola (corpo leggermente più piccolo).
const BEZOAR_TAIL_RADIUS: float = 0.45
const BEZOAR_TAIL_ANCHOR_RATIO: float = 0.95

# --- Sagoma WOLF (build_wolf_mesh) ---
# Prima specie PREDATRICE a ricevere una sagoma dedicata — la
# pipeline di forma (_get_silhouette_geometry/_build_mesh_from_geometry) è comunque generica
# rispetto a prede/predatori, nessun adattamento richiesto. Corpo da canide: taper testa/coda più
# marcato di deer (0.8/1.05) ma meno estremo del muso a goccia di rabbit (0.55/1.25) — un lupo si
# legge con un muso distintamente più stretto delle spalle/anche, non uniforme come un cervide né
# a goccia come un leporide.
const WOLF_BODY_FRONT_WIDTH_RATIO: float = 0.65
const WOLF_BODY_REAR_WIDTH_RATIO: float = 1.1
# Orecchie piccole, dritte, "a punta" e leggermente in avanti — più vicine all'assetto "all'erta"
# di deer (60°) che a quello quasi orizzontale di boar (45°), ma con angolo intermedio (42°) per
# leggersi più aguzze/dritte-in-avanti di quelle "aperte lateralmente" del cervo.
const WOLF_EAR_ANCHOR_RATIO: float = 0.87
const WOLF_EAR_ANCHOR_LATERAL_RATIO: float = 0.45
const WOLF_EAR_ANGLE_FROM_HEADING: float = 42.0 * PI / 180.0
# Coda ellittica allungata lungo l'asse del corpo (stesso meccanismo a due raggi di tarpan/
# wild_donkey), qui per rendere la coda folta e distesa tipica del lupo — non un batuffolo/
# moncherino come le prede erbivore di taglia comparabile (deer/boar), l'unico tratto di sagoma
# condiviso con gli equidi pur non essendone uno.
const WOLF_TAIL_RADIUS_X: float = 0.9
const WOLF_TAIL_RADIUS_Y: float = 0.35
const WOLF_TAIL_ANCHOR_RATIO: float = 1.0

# --- Sagoma PARTRIDGE (build_partridge_mesh) ---
# Prima specie non-mammifero a ricevere una sagoma: nessuna nuova geometria nella pipeline
# generica, lo slot "orecchie" viene qui riusato come ALI RIPIEGATE invece che orecchie/corna.
# Corpo quasi uniforme come deer (front/rear vicini) — un uccello non ha un muso da assottigliare
# come rabbit, si legge meglio tondeggiante che a goccia.
const PARTRIDGE_BODY_FRONT_WIDTH_RATIO: float = 0.8
const PARTRIDGE_BODY_REAR_WIDTH_RATIO: float = 1.05
# Ali ripiegate: ancorate a META' corpo (anchor_ratio basso, non vicino alla testa come le
# orecchie di rabbit/deer) e angolate NETTAMENTE all'indietro (155°, il valore più arretrato di
# tutto il roster, oltre i 140° delle corna di mouflon) così si leggono come ali chiuse contro il
# fianco puntate verso la coda, non come orecchie/corna dritte o laterali.
const PARTRIDGE_EAR_ANCHOR_RATIO: float = 0.3
const PARTRIDGE_EAR_ANCHOR_LATERAL_RATIO: float = 0.95
const PARTRIDGE_EAR_ANGLE_FROM_HEADING: float = 155.0 * PI / 180.0
# Coda piccola e compatta (ventaglio di penne), la più piccola del roster insieme a boar.
const PARTRIDGE_TAIL_RADIUS: float = 0.35
const PARTRIDGE_TAIL_ANCHOR_RATIO: float = 0.85

# Dimensioni/colore di riferimento per specie, usati da MacroCellScene per costruire la mesh sul
# campo (build_rabbit_mesh/build_deer_mesh) E da AnimalSilhouetteIcon per l'icona del filtro Fauna
# (WorldInfoPanel) — un'unica fonte di verità, non due valori duplicati che potrebbero
# disallinearsi se uno dei due punti venisse tarato di nuovo senza ricordarsi dell'altro.
const RABBIT_BODY_LENGTH: float = 3.0
const RABBIT_BODY_WIDTH: float = 1.3
const RABBIT_EAR_LENGTH: float = 2.7
const RABBIT_EAR_WIDTH: float = 0.9
const RABBIT_COLOR: Color = Color(0.93, 0.91, 0.87, 0.95)

const DEER_BODY_LENGTH: float = 5.5
const DEER_BODY_WIDTH: float = 2.2
const DEER_EAR_LENGTH: float = 1.4
const DEER_EAR_WIDTH: float = 0.6
const DEER_COLOR: Color = Color(0.55, 0.4, 0.25, 0.95)

const BOAR_BODY_LENGTH: float = 4.5
const BOAR_BODY_WIDTH: float = 2.4
const BOAR_EAR_LENGTH: float = 1.0
const BOAR_EAR_WIDTH: float = 0.5
const BOAR_COLOR: Color = Color(0.25, 0.18, 0.12, 0.95)

# Corpo più allungato/snello di tutte le altre specie (rapporto lunghezza:larghezza ~3.25:1,
# contro il ~2.5:1 di deer) per leggersi come un animale più "rangy"/filiforme — non esiste un
# concetto di zampe in questa sagoma generica (corpo+2 orecchie+coda, condivisa da ogni specie),
# quindi "gambe lunghe" è approssimato solo con la snellezza del corpo, non con arti disegnati.
const TARPAN_BODY_LENGTH: float = 6.5
const TARPAN_BODY_WIDTH: float = 2.0
const TARPAN_EAR_LENGTH: float = 1.2
const TARPAN_EAR_WIDTH: float = 0.5
# Tonalità "grullo"/topo, richiamo storico al mantello del tarpan — desaturata verso il grigio
# (a differenza del bruno caldo e saturo di DEER_COLOR) così le due specie restano distinguibili
# a colpo d'occhio anche a icona piccola.
const TARPAN_COLOR: Color = Color(0.5, 0.5, 0.47, 0.95)

# Più piccolo di tarpan su entrambi gli assi (5.8x2.1 contro 6.5x2.0) ma rapporto L:W più basso
# (~2.76:1 contro ~3.25:1) — leggermente più tozzo come da design, non solo "un tarpan rimpicciolito".
# Orecchie lunghe (vedi WILD_DONKEY_EAR_* sopra) sono il tratto distintivo principale rispetto a
# tarpan/deer. Colore grigio-brunastro, intermedio tra il grigio neutro di TARPAN_COLOR e il
# bruno caldo di DEER_COLOR — distinguibile da entrambi a colpo d'occhio.
const WILD_DONKEY_BODY_LENGTH: float = 5.8
const WILD_DONKEY_BODY_WIDTH: float = 2.1
const WILD_DONKEY_EAR_LENGTH: float = 2.0
const WILD_DONKEY_EAR_WIDTH: float = 0.55
const WILD_DONKEY_COLOR: Color = Color(0.55, 0.48, 0.4, 0.95)

# La specie più grande finora (corpo massiccio come boar ma di dimensioni maggiori, corna incluse
# nello slot "orecchie" — vedi costanti AUROCHS_EAR_* sopra). Colore bruno-nerastro pieno, fedele
# al mantello scuro dell'aurochs storico (i maschi erano quasi neri, le femmine bruno-rossicce) —
# NON il bianco a macchie nere tipico delle mucche domestiche moderne: il sistema di rendering
# assegna un unico colore uniforme per specie (vedi _build_mesh_from_geometry, un solo
# st.set_color() per l'intera sessione SurfaceTool, condiviso da tutte le istanze via MultiMesh),
# quindi un pattern a macchie sarebbe identico su ogni singolo individuo e illeggibile alla scala
# di rendering effettiva (icone/gruppi di poche decine di px) — riservato come idea per una futura
# mucca domestica, non implementato qui.
const AUROCHS_BODY_LENGTH: float = 7.5
const AUROCHS_BODY_WIDTH: float = 3.4
const AUROCHS_EAR_LENGTH: float = 2.5
const AUROCHS_EAR_WIDTH: float = 0.35
const AUROCHS_COLOR: Color = Color(0.14, 0.1, 0.08, 0.95)

# Il più piccolo tra i grandi erbivori "veri" (sopra rabbit, sotto boar — vedi confronto body
# LENGTH×WIDTH nel report di implementazione): 3.8x1.7, contro il 4.5x2.4 di boar e il 3.0x1.3 di
# rabbit. Rapporto L:W basso (~2.24:1) per leggersi come "compatto" invece che filiforme. Corna
# nello slot "orecchie" (vedi MOUFLON_EAR_* sopra) proporzionalmente vistose rispetto al corpo
# ridotto. Colore bruno-grigiastro, intermedio tra il grigio neutro di TARPAN_COLOR e il bruno
# scuro di BOAR_COLOR — distinguibile da entrambi.
const MOUFLON_BODY_LENGTH: float = 3.8
const MOUFLON_BODY_WIDTH: float = 1.7
const MOUFLON_EAR_LENGTH: float = 1.4
const MOUFLON_EAR_WIDTH: float = 0.4
const MOUFLON_COLOR: Color = Color(0.42, 0.35, 0.3, 0.95)

# Taglia comparabile a mouflon (3.7x1.65 contro 3.8x1.7, vedi confronto nel report di
# implementazione) — leggermente più piccola/snella, stesso rapporto L:W (~2.24:1, stesso
# archetipo "compatto" di mouflon). Corna (vedi BEZOAR_EAR_* sopra) sensibilmente più lunghe di
# quelle di mouflon (~0.57x body_length contro ~0.37x) per leggersi come il tratto dominante
# della sagoma, a lama invece che a corno spesso ricurvo — larghezza aumentata di pari passo
# (non solo la lunghezza) così restano leggibili come lama anche alla lunghezza maggiore, invece
# di assottigliarsi fino a somigliare ad antenne. Colore grigio chiaro, nettamente più chiaro del
# bruno-grigiastro di MOUFLON_COLOR e anche più grigio/meno bruno del WILD_DONKEY_COLOR —
# distinguibile da entrambi a colpo d'occhio.
const BEZOAR_BODY_LENGTH: float = 3.7
const BEZOAR_BODY_WIDTH: float = 1.65
const BEZOAR_EAR_LENGTH: float = 2.1
const BEZOAR_EAR_WIDTH: float = 0.35
const BEZOAR_COLOR: Color = Color(0.58, 0.56, 0.52, 0.95)

# Prima specie predatrice: taglia media, tra boar (4.5x2.4, tozzo) e aurochs (7.5x3.4, massiccio)
# ma con rapporto L:W più snello di entrambi (~2.63:1 contro ~1.88:1 di boar) — legge come un
# animale magro e agile, non massiccio. Orecchie compatte (vicine a deer/boar in valore assoluto),
# coerenti con la sagoma "a punta" definita da WOLF_EAR_* sopra. Colore grigio-brunastro freddo e
# desaturato: distinto dal grigio quasi neutro/caldo di TARPAN_COLOR (0.5, 0.5, 0.47) per una
# tonalità più scura e leggermente più fredda, e dal bruno-grigiastro più caldo di MOUFLON_COLOR
# (0.42, 0.35, 0.3) per essere meno saturo/più grigio — la lettura "mantello da lupo" richiesta,
# distinguibile da entrambi a colpo d'occhio.
const WOLF_BODY_LENGTH: float = 5.0
const WOLF_BODY_WIDTH: float = 1.9
const WOLF_EAR_LENGTH: float = 1.1
const WOLF_EAR_WIDTH: float = 0.45
const WOLF_COLOR: Color = Color(0.38, 0.37, 0.35, 0.95)

# La sagoma più piccola del roster (1.8x1.1, contro 3.0x1.3 di rabbit, finora la più piccola) —
# rapporto L:W basso (~1.6:1) per leggersi tondeggiante come un uccello tozzo, non allungato come
# un mammifero. Colore bruno-rossiccio caldo, richiamo al piumaggio fulvo della starna reale —
# distinto dal grigio-brunastro freddo di TARPAN_COLOR/WILD_DONKEY_COLOR e dal bruno più
# scuro/saturo di DEER_COLOR.
const PARTRIDGE_BODY_LENGTH: float = 1.8
const PARTRIDGE_BODY_WIDTH: float = 1.1
const PARTRIDGE_EAR_LENGTH: float = 0.5
const PARTRIDGE_EAR_WIDTH: float = 0.35
const PARTRIDGE_COLOR: Color = Color(0.68, 0.5, 0.32, 0.95)

# Individui animali step 1: un'istanza disegnata = un animale reale della quota di questa cella
# (AnimalRules.visual_group_size non è più letto — un individuo non rappresenta più N animali).
# species_name arriva da configure(params["species_name"]) ed è copiato su ogni individuo generato.
var species_name: String = ""
var move_speed: float = 0.0 # microcelle/giorno di gioco
var turn_rate: float = 0.0 # radianti/giorno di gioco massimi di deriva casuale della direzione

# Cluster: stessa popolazione -> quanti gruppi disegnare, arriva da AnimalRules.max_individuals_per_cluster
# (letto dal chiamante, mai hardcoded qui). Un cluster è un punto che vaga con la STESSA logica
# di un gruppo (deriva + rimbalzo, vedi _clusters sotto) ma non viene disegnato: serve solo da
# centro verso cui i gruppi che gli appartengono vengono debolmente attratti (vedi
# _apply_cluster_attraction), niente vero flocking (no separazione/allineamento tra gruppi, no
# attrazione tra cluster diversi).
var max_individuals_per_cluster: int = 1
var cluster_comfort_radius: float = 5.0 # microcelle: entro questo raggio dal centro-cluster nessuna trazione
var cluster_attraction_strength: float = 12.0 # tasso per giorno di gioco della trazione oltre il raggio comfort

# Movimento a balzi dei gruppi (vedi AnimalVisualGroup.MacroPhase/MicroPhase e _update_group_phase),
# arrivano da AnimalRules (letti dal chiamante, mai hardcoded qui). move_speed sopra resta usato
# solo per il vagare continuo dei centri-cluster invisibili. TEMPO DI GIOCO: hop_speed in
# microcelle/giorno di gioco, tutte le durate in giorni di gioco (vedi AnimalRules e _process).
var hop_speed: float = 0.0
# Andature quando vaga (AnimalRules.walk_speed_fraction, run_phase_chance).
var walk_speed_fraction: float = 1.0
# Preda grossa (AnimalRules.max_hunters > 1, 2026-11-11): esce dalla zona degli edifici al passo; le piccole (coniglio,
# pernice) di corsa come prima (_walk_out_of_building_zone).
var _is_big_prey: bool = false
var run_phase_chance: float = 0.0
var movement_phase_duration_min: float = 0.25
var movement_phase_duration_max: float = 0.625
var rest_phase_duration_min: float = 0.375
var rest_phase_duration_max: float = 0.875
var hop_duration_min: float = 0.025
var hop_duration_max: float = 0.05
var hop_pause_min: float = 0.0125
var hop_pause_max: float = 0.0375

# Scala visiva (young, adult, old) applicata per-istanza in _write_instance_transform, arriva da
# AnimalRules.size_multiplier_by_age (letto dal chiamante, mai hardcoded qui) — indicizzato da
# GameTypes.AgeBand. Default [1,1,1]: nessuna scala per specie che non lo passano esplicitamente
# (compatibilità con set_population, il fallback non age-aware, che tagga tutto ADULT).
var size_multiplier_by_age: Array = [1.0, 1.0, 1.0]
# AnimalRules.max_health della specie (adulto), risolto in configure (2026-09-26, caccia step 1) —
# base della salute iniziale di ogni individuo, scalata per fascia d'età (_max_health_for).
var _adult_max_health: float = 0.0

# Se assegnato (vedi MacroCellScene._ready), i gruppi si muovono solo quando clock.is_playing
# è true — stesso orologio che governa l'avanzamento giorno/anno, così i conigli si fermano
# in pausa e durante le finestre di dialogo bloccanti (che già mettono in pausa il clock, vedi
# _on_blocking_dialog_visibility_changed). Dà anche il delta in giorni di gioco usato da tutto il
# movimento (vedi _game_day_delta). Se null (nessun clock assegnato), il movimento resta sempre
# attivo, al ritmo della velocità 1x.
var clock: GameClockController = null

# Test di visibilità fog of war per microcella (Vector2i -> bool), assegnato come il clock da chi
# istanzia il renderer — GameScene._activate_live_cell lo lega a FogOfWarRenderer.
# is_animal_visible_at della stessa cella (in raggio o dettaglio fresco). Callable invece di un
# riferimento a FogOfWarRenderer, così questo renderer (layer simulation) non dipende da una classe
# di gameplay. Applicato in _write_instance_transform a OGNI frame: un'istanza in una microcella
# non visibile non si disegna (scala zero), senza toccare posizione né movimento — gli animali
# restano su tutta la macrocella e possono entrare nella zona visibile da fuori. Non valida
# (default, es. MacroCellScene senza fog): tutti visibili, comportamento di sempre.
var visibility_test: Callable = Callable()

# Contatore id individui, condiviso da TUTTI i renderer (static) per l'intera sessione: un id non
# viene mai riassegnato, nemmeno a un individuo di un'altra cella/specie o a uno rigenerato dopo
# la riattivazione di una cella. Non persistito (nessun salvataggio degli individui in questo step).
static var _next_individual_id: int = 1

# Registro degli individui vivi di TUTTI i renderer (2026-09-26, caccia step 2): id -> AnimalVisualGroup.
# Permette a chi insegue un animale (ApproachPreyAction/AimAction/ThrowAction) di ritrovarlo per id senza
# conoscere GameScene né tenere un riferimento che resterebbe vivo in memoria dopo la rimozione.
# Mantenuto in un solo punto per ogni caso: aggiunta in _make_individual/restore_individuals,
# rimozione in _remove_individuals_by_id, restore_individuals (individui sostituiti) e _exit_tree
# (renderer distrutto con la sua cella). Non persistito: si ricostruisce da sé con gli individui.
static var _live_individuals: Dictionary = {}
# Renderer di ciascun individuo vivo (id -> AnimalGroupRenderer), aggiornato negli stessi punti di
# _live_individuals (2026-09-26, caccia — preda persa di vista): serve a is_live_individual_in_sight per
# usare il test di visibilità del renderer che la disegna.
static var _live_individual_renderers: Dictionary = {}

# --- Disagio e fuga (2026-09-26, richiesta utente — comportamento degli animali, step 2) ---
#
# Disagio (sempre attivo): ogni BEHAVIOR_CHECK_INTERVAL_SEC secondi REALI il renderer chiede a
# disturbance_source le posizioni di umani ed edifici completi (UNA chiamata per controllo) e, per
# ogni individuo e centro-cluster, calcola una direzione e un'intensità di allontanamento
# (_evaluate_avoidance, curva AVOID_CURVE_EXPONENT). Per gli individui non è un bersaglio da inseguire:
# è una TENDENZA applicata solo quando l'animale inizia un balzo (_apply_avoidance_on_hop), che piega un
# poco la direzione e lascia agire la deriva casuale tra un balzo e l'altro — balzi, velocità e pause
# restano quelli normali. I centri-cluster (moto continuo, senza pause) ricevono una spinta per frame
# molto più debole (CLUSTER_AVOID_STEER_RATE), così non trascinano più l'intero gruppetto in linea retta.
# Fuga (solo su evento): trigger_flee (statica, chiamata da ThrowAction a ogni lancio) mette in fuga ogni
# individuo entro flee_radius dal punto del tiro, in tutti i renderer vivi: corsa dritta a hop_speed,
# senza pause, per FLEE_DURATION_DAYS, poi comportamento normale.
# Tutte le costanti di taratura sono in cima al file.

# Sorgenti di disturbo della cella, assegnate come visibility_test da chi istanzia il renderer
# (GameScene._activate_live_cell): Callable senza argomenti che ritorna {"humans": Array[Vector2],
# "buildings": Array[Vector2]} in coordinate LOCALI di questa cella (microcelle, anche fuori da 0..100
# per chi sta nelle celle vicine). Callable invece di un riferimento a GameScene, così questo renderer
# (layer simulation) non dipende da una classe di gameplay. Non valido (MacroCellScene) = nessun disagio.
var disturbance_source: Callable = Callable()
# Collisione con gli ostacoli (2026-09-27, pathfinding step 4): Callable(Vector2i microcella) -> bool "microcella
# bloccata?", assegnato da GameScene._setup_animal_renderer (PathfindingService.blocked_test_for). Callable perché
# questo renderer (layer simulation) non conosce LiveMacroCell. Non valido (MacroCellScene) = nessuna collisione.
var blocked_test: Callable = Callable()
# Raggi della specie (AnimalRules, letti in configure), in microcelle.
var discomfort_radius: float = 0.0
var flee_radius: float = 0.0
var building_avoidance_radius: float = 0.0
# Edifici da cui tenere lontani i centri dei gruppetti (centri in coordinate locali, MOVEMENT esclusi): ultimo valore
# letto da disturbance_source in _run_disturbance_check, usato a ogni frame da _push_cluster_out_of_buildings.
var _cluster_avoid_buildings: Array = []
# Aree da evitare per i centri dei gruppetti (2026-11-09, SnareService: zona di un laccio dopo una cattura), in microcelle:
# un centro dentro viene spinto fuori dal lato più vicino, come dagli edifici.
var avoid_rects: Array[Rect2] = []
# Raggio vero degli edifici per chi gironzola (2026-11-01, richiesta utente): griglia WIDTH×HEIGHT, 1 = microcella entro
# building_avoidance_radius di uno di _cluster_avoid_buildings. Vuota = nessuna zona. Ricostruita solo se quegli edifici
# cambiano (_update_building_zone), così il controllo a ogni passo non dipende da quanti edifici ci sono.
var _building_zone: PackedByteArray = PackedByteArray()
var _building_zone_sources: Array = []
var _building_zone_revision: int = 0
# Griglia dei percorsi delle mandrie in cammino (PathfindingService.build_zone_grid), tenuta solo finché qualcuno cammina.
var _herd_zone_grid: AStarGrid2D = null
var _herd_zone_grid_version: int = -1
var _herd_zone_grid_revision: int = -1
# Reattività della specie al disagio (AnimalRules.avoidance_strength, risolta in configure): frazione per
# balzo usata da _apply_avoidance_on_hop. Default AVOID_BIAS_PER_HOP per le specie che non la dichiarano.
var avoidance_strength: float = AVOID_BIAS_PER_HOP
# Reazioni a edifici precisi (2026-11-01, passo 7b.2; dati: AnimalRules.building_reactions), per chi ne ha: posizione
# (microcelle) e raggio col segno (+ respinge, − attira), stessi indici. Agiscono su STAND_AROUND. Oggi li passa solo il
# copione di una visita (WildAnimalVisitService.spawn_bodies): la fauna del mondo resta col disagio di sempre.
var reaction_points: Array[Vector2] = []
var reaction_radii: Array[float] = []
# Zone in cui CHASE non entra (centri in microcelle e raggio di ciascuna, stessi indici): chi insegue si ferma al bordo.
var chase_no_enter_points: Array[Vector2] = []
var chase_no_enter_radii: Array[float] = []
# Mandria che sta uscendo dalla cella (start_herd_leaving), e chi è arrivato al bordo in questo fotogramma.
var _herd_leaving: bool = false
var _herd_exited_ids: Dictionary = {}
# Fosse (2026-11-14, richiesta utente — "spingere verso le fosse", passo 1): microcelle coperte dalle fosse ancora vuote di
# questa cella per questa specie (microcella -> microcella della fossa: la fossa e le 8 attorno, stesso giorno), rinnovate
# ogni ora da SnareService.sample_hour, e chi decide se un animale IN FUGA che entra in una di quelle microcelle ci cade
# (Callable(renderer, individuo, microcella della fossa) -> bool, che registra la preda). Chi cade lo toglie il renderer dopo il giro.
# _pit_last_lot: fossa che l'individuo sta attraversando ((-1, -1) = nessuna), così ogni passaggio è un tiro solo.
var pit_lots: Dictionary = {}
var pit_fall_test: Callable = Callable()
var _pit_last_lot: Dictionary = {}
var _fallen_ids: Dictionary = {}
# Secondi reali al prossimo controllo: parte da un valore casuale così i renderer di celle e specie
# diverse non controllano tutti nello stesso frame.
var _behavior_check_timer: float = 0.0
# Renderer vivi (per trigger_flee): aggiunti in configure, tolti in _exit_tree.
static var _live_renderers: Array = []

# Macrocella di questo renderer (assegnata da GameScene all'attivazione della cella, caccia step 2),
# copiata su ogni individuo (AnimalVisualGroup.macro_coords). Default (0,0) dove nessuno la assegna
# (MacroCellScene): lì nessuno insegue animali.
var macro_coords: Vector2i = Vector2i.ZERO

var _groups: Array = [] # Array[AnimalVisualGroup], un elemento per individuo (id > 0)
# Lato (una delle 4 direzioni) da cui la mandria esce attraversando la cella, ZERO se vaga e basta (set_herd_exit_side).
var herd_exit_side: Vector2i = Vector2i.ZERO
var _herd_exit_reported: bool = false
signal herd_exit_reached
var _clusters: Array = [] # Array[AnimalVisualGroup], riusata come "centro mobile", mai disegnata
var _multimesh: MultiMesh
var _multimesh_instance: MultiMeshInstance2D
var _configured: bool = false


# "mesh" è una ArrayMesh già costruita dal chiamante tramite la funzione statica dedicata alla
# specie (build_rabbit_mesh/build_deer_mesh/...) — questa classe non sa e non deve sapere come è
# fatta la sagoma di una specie, riceve solo il risultato finito. Nessun default: un chiamante
# che non la passa è un bug reale (specie senza sagoma configurata), meglio un errore rumoroso
# che un coniglio-fallback silenzioso per una specie che non lo è.
func configure(params: Dictionary) -> void:
	species_name = String(params.get("species_name", ""))
	move_speed = float(params.get("move_speed", 24.0))
	turn_rate = float(params.get("turn_rate", 12.0))
	max_individuals_per_cluster = max(int(params.get("max_individuals_per_cluster", 1)), 1)
	cluster_comfort_radius = float(params.get("cluster_comfort_radius", 5.0))
	cluster_attraction_strength = float(params.get("cluster_attraction_strength", 12.0))
	hop_speed = float(params.get("hop_speed", 48.0))
	walk_speed_fraction = float(params.get("walk_speed_fraction", 1.0))
	run_phase_chance = float(params.get("run_phase_chance", 0.0))
	movement_phase_duration_min = float(params.get("movement_phase_duration_min", 0.25))
	movement_phase_duration_max = float(params.get("movement_phase_duration_max", 0.625))
	rest_phase_duration_min = float(params.get("rest_phase_duration_min", 0.375))
	rest_phase_duration_max = float(params.get("rest_phase_duration_max", 0.875))
	hop_duration_min = float(params.get("hop_duration_min", 0.025))
	hop_duration_max = float(params.get("hop_duration_max", 0.05))
	hop_pause_min = float(params.get("hop_pause_min", 0.0125))
	hop_pause_max = float(params.get("hop_pause_max", 0.0375))
	size_multiplier_by_age = params.get("size_multiplier_by_age", [1.0, 1.0, 1.0])
	# Salute di un adulto (caccia, step 1): letta dalle regole della specie qui, una volta, invece di
	# aggiungerla a ciascuno dei dizionari di parametri costruiti per specie da GameScene/MacroCellScene.
	var species_rules := AnimalCalculator.get_animal_rules(species_name)
	_adult_max_health = species_rules.max_health if species_rules != null else 0.0
	# Disagio e fuga (comportamento step 2): raggi della specie, stessa lettura una tantum.
	if species_rules != null:
		discomfort_radius = species_rules.discomfort_radius
		flee_radius = species_rules.flee_radius
		building_avoidance_radius = species_rules.building_avoidance_radius
		_is_big_prey = species_rules.max_hunters > 1
		# Valore negativo (default di AnimalRules) = specie che non la dichiara: resta AVOID_BIAS_PER_HOP.
		if species_rules.avoidance_strength >= 0.0:
			avoidance_strength = species_rules.avoidance_strength
	_behavior_check_timer = randf() * BEHAVIOR_CHECK_INTERVAL_SEC
	if not _live_renderers.has(self):
		_live_renderers.append(self)

	var mesh: ArrayMesh = params["mesh"]

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_multimesh.mesh = mesh
	_multimesh.instance_count = 0

	_multimesh_instance = MultiMeshInstance2D.new()
	_multimesh_instance.multimesh = _multimesh
	add_child(_multimesh_instance)

	_configured = true


# Puro toggle di visibilità: il movimento resta governato solo da clock.is_playing (play/pausa
# del tempo), nessun concetto separato di "freeze" — se il giocatore vuole fermarli mette in
# pausa il gioco, questo bottone serve solo a non vederli (es. mentre costruisce).
func set_animals_visible(v: bool) -> void:
	if _multimesh_instance != null:
		_multimesh_instance.visible = v


# Fallback per specie che non tracciano age band (track_age_bands false): stessa riconciliazione
# per id di set_population_by_age sotto, con l'intera quota della cella taggata ADULT (scala fissa
# size_multiplier_by_age[ADULT], 1.0 se non impostato). Un individuo per animale.
func set_population(total_population: int) -> void:
	if not _configured:
		return

	_apply_band_targets({
		GameTypes.AgeBand.YOUNG: 0,
		GameTypes.AgeBand.ADULT: max(total_population, 0),
		GameTypes.AgeBand.OLD: 0,
	})


# Specie con track_age_bands=true: la quota della cella arriva già ripartita per fascia
# (chiamante: GameScene, dalla mandria del riquadro). Ogni
# fascia è riconciliata INDIPENDENTEMENTE dalle altre — _groups resta un unico array misto: il
# movimento/cluster restano indifferenti alla fascia, solo l'aspetto (scala per age_band in
# _write_instance_transform) cambia. Alla prima chiamata dopo l'attivazione della cella (_groups
# vuoto) genera un individuo per ogni animale della quota.
func set_population_by_age(young: int, adult: int, old: int) -> void:
	if not _configured:
		return

	_apply_band_targets({
		GameTypes.AgeBand.YOUNG: max(young, 0),
		GameTypes.AgeBand.ADULT: max(adult, 0),
		GameTypes.AgeBand.OLD: max(old, 0),
	})


# Riconciliazione per id in tre fasi, in quest'ordine:
# 1. rimozioni: per ogni fascia in eccesso, individui scelti a caso e tolti per id;
# 2. centri-cluster: numero ricalcolato sulla popolazione FINALE (_sync_cluster_count); chi
#    apparteneva a un centro rimosso viene riassegnato (_reassign_orphaned_individuals), tutti gli
#    altri tengono il proprio centro — l'appartenenza non dipende mai dalla posizione nell'array;
# 3. nascite: ogni nuovo individuo riceve alla nascita il centro meno popolato e nasce già
#    dentro il suo raggio di comfort (_make_individual), invece che in un punto qualunque della
#    macrocella.
# Gli individui sopravvissuti mantengono id, posizione, centro e ordine relativo.
func _apply_band_targets(targets: Dictionary) -> void:
	var total_population: int = 0
	for age_band in targets:
		_remove_excess_in_band(age_band, int(targets[age_band]))
		total_population += int(targets[age_band])

	_sync_cluster_count(total_population)
	_reassign_orphaned_individuals()

	for age_band in targets:
		_add_missing_in_band(age_band, int(targets[age_band]))

	_refresh_instances()


# Se la fascia ha più individui di `target`, sceglie a caso quali rimuovere (non "l'ultimo della
# fascia", così a sparire non sono sempre i più recenti) e li toglie per id.
func _remove_excess_in_band(age_band: GameTypes.AgeBand, target: int) -> void:
	var band_ids: Array[int] = []
	for individual in _groups:
		if individual.age_band == age_band:
			band_ids.append(individual.id)
	if band_ids.size() <= target:
		return

	band_ids.shuffle()
	var ids_to_remove: Dictionary = {}
	for i in range(band_ids.size() - target):
		ids_to_remove[band_ids[i]] = true
	_remove_individuals_by_id(ids_to_remove)


# Se la fascia ha meno individui di `target`, ne genera di nuovi IN CODA a _groups, ciascuno
# assegnato al centro meno popolato in quel momento (i nuovi si distribuiscono tra i centri
# invece di accumularsi tutti sullo stesso).
func _add_missing_in_band(age_band: GameTypes.AgeBand, target: int) -> void:
	var current: int = 0
	for individual in _groups:
		if individual.age_band == age_band:
			current += 1
	if current >= target or _clusters.is_empty():
		return

	var counts := _cluster_member_counts()
	for i in range(target - current):
		var cluster_index := _least_filled_cluster(counts)
		counts[cluster_index] += 1
		_groups.append(_make_individual(age_band, cluster_index))


# Rimuove da _groups gli individui il cui id è in `ids` (Dictionary id -> true), preservando
# l'ordine dei rimanenti. Unico punto di rimozione degli individui.
func _remove_individuals_by_id(ids: Dictionary) -> void:
	if ids.is_empty():
		return
	var kept: Array = []
	for individual in _groups:
		if not ids.has(individual.id):
			kept.append(individual)
		else:
			_live_individuals.erase(individual.id)
			_live_individual_renderers.erase(individual.id)
	_groups = kept


# Numero di individui attualmente istanziati (uno per animale) — letto dal riepilogo debug di
# GameScene per confrontarlo con la quota della cella.
func get_individual_count() -> int:
	return _groups.size()



# --- Selezione (AnimalSelectorController / GameScene) ---
# Gli individui restano posseduti da questo renderer: chi li legge da fuori non li modifica mai.

const SELECTION_RING_COLOR := Color(1.0, 1.0, 1.0, 0.9) # stesso bianco dell'anello umano (HumanIndividualView)
const SELECTION_RING_WIDTH: float = 0.55 # stesso spessore a schermo dell'anello umano (~0.55 px)
# L'anello sta sempre un po' fuori dalla sagoma (margine) e mai sotto un raggio minimo, così resta
# leggibile anche attorno a un cucciolo di coniglio (~1 px).
const SELECTION_RING_MARGIN_PX: float = 1.5
const SELECTION_RING_MIN_RADIUS_PX: float = 2.5
const SELECTION_RING_SEGMENTS: int = 24

# Id dell'individuo selezionato in QUESTO renderer (0 = nessuno) — l'anello è disegnato da _draw.
var _selected_individual_id: int = 0


# Array[AnimalVisualGroup] degli individui (per riferimento, sola lettura per chi lo riceve).
func get_individuals() -> Array:
	return _groups


func get_individual_by_id(individual_id: int) -> AnimalVisualGroup:
	if individual_id <= 0:
		return null
	for individual in _groups:
		if individual.id == individual_id:
			return individual
	return null


# Animali di questo renderer mostrati (toggle "animali" della barra di debug, set_animals_visible).
func are_animals_shown() -> bool:
	return _multimesh_instance != null and _multimesh_instance.visible


# Stesso test del disegno (visibility_test sulla microcella dell'individuo, vedi
# _write_instance_transform), più il toggle di visibilità: un animale che non si vede non è
# selezionabile né evidenziato.
func is_individual_visible(individual: AnimalVisualGroup) -> bool:
	return individual != null and are_animals_shown() and _is_visible_now(individual.position)


func set_selected_individual(individual_id: int) -> void:
	_selected_individual_id = individual_id
	queue_redraw()


func clear_selected_individual() -> void:
	if _selected_individual_id == 0:
		return
	_selected_individual_id = 0
	queue_redraw()


# Anello attorno all'individuo selezionato, nello stesso spazio pixel delle istanze MultiMesh
# (posizione × CELL_SIZE). Raggio dal bounding box della mesh della specie (quindi proporzionato
# alla taglia) × scala d'età, più un margine. Il nodo disegna PRIMA dei figli (il MultiMesh), quindi
# l'anello resta sotto la sagoma, che ci sta dentro.
func _draw() -> void:
	if _selected_individual_id <= 0:
		return
	var individual := get_individual_by_id(_selected_individual_id)
	if not is_individual_visible(individual):
		return
	draw_arc(
		individual.position * CELL_SIZE, _selection_ring_radius(individual), 0.0, TAU,
		SELECTION_RING_SEGMENTS, SELECTION_RING_COLOR, SELECTION_RING_WIDTH
	)


func _selection_ring_radius(individual: AnimalVisualGroup) -> float:
	var base_radius: float = 0.0
	if _multimesh != null and _multimesh.mesh != null:
		var aabb: AABB = _multimesh.mesh.get_aabb()
		base_radius = maxf(
			maxf(absf(aabb.position.x), absf(aabb.end.x)),
			maxf(absf(aabb.position.y), absf(aabb.end.y))
		)
	var age_scale: float = 1.0
	if individual.age_band >= 0 and individual.age_band < size_multiplier_by_age.size():
		age_scale = float(size_multiplier_by_age[individual.age_band])
	return maxf(base_radius * age_scale + SELECTION_RING_MARGIN_PX, SELECTION_RING_MIN_RADIUS_PX)


# --- Salvataggio (individui animali step 2) ---
# Solo per rendere identico "salva e ricarica": GameScene legge gli individui delle celle vive con
# get_individuals_snapshot prima di salvare e li ricostruisce con restore_individuals subito dopo
# la costruzione del renderer, PRIMA della prima riconciliazione con la popolazione. Direzione e
# fase del movimento a balzi non sono salvate (ripartono casuali), né i centri-cluster: questi
# vengono ricostruiti dalle posizioni salvate (vedi _cluster_restored_individuals).

static func get_next_individual_id() -> int:
	return _next_individual_id


# Mai all'indietro: un id già assegnato in questa sessione non viene riusato nemmeno dopo aver
# caricato un salvataggio con un contatore più basso.
static func set_next_individual_id(value: int) -> void:
	_next_individual_id = max(_next_individual_id, value)


# Soli tipi JSON-nativi, nell'ordine di _groups.
func get_individuals_snapshot() -> Array:
	var result: Array = []
	for individual in _groups:
		result.append({
			"id": individual.id,
			"species": individual.species_name,
			"age_band": int(individual.age_band),
			"x": individual.position.x,
			"y": individual.position.y,
			# Salute corrente (2026-09-26, caccia step 2): un animale ferito resta ferito dopo un salvataggio.
			"health": individual.health,
		})
	return result


# Ricostruisce gli individui così come salvati (id, fascia d'età, posizione), sostituendo quelli
# presenti. `entries`: stesso formato di get_individuals_snapshot (numeri JSON anche come float).
# Il contatore degli id viene portato oltre l'id più alto ricostruito, per non riusarlo mai.
func restore_individuals(entries: Array) -> void:
	if not _configured:
		return

	_unregister_all_individuals()
	_groups.clear()
	for entry in entries:
		var age_band := int(entry.get("age_band", GameTypes.AgeBand.ADULT)) as GameTypes.AgeBand
		var individual := _make_random_group(age_band)
		individual.id = int(entry.get("id", 0))
		individual.species_name = String(entry.get("species", species_name))
		individual.position = Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))
		individual.cluster_index = -1
		individual.macro_coords = macro_coords
		# Salute salvata (caccia step 2); save precedenti senza la chiave = massimo per la sua età.
		individual.health = float(entry.get("health", _max_health_for(age_band)))
		if individual.id <= 0:
			# Difensivo: un individuo senza id valido ne riceve uno nuovo invece di restare id 0
			# (riservato ai centri-cluster).
			individual.id = _next_individual_id
		_next_individual_id = max(_next_individual_id, individual.id + 1)
		_groups.append(individual)
		_live_individuals[individual.id] = individual
		_live_individual_renderers[individual.id] = self

	_sync_cluster_count(_groups.size())
	_cluster_restored_individuals()
	_refresh_instances()


# Centri per individui ricostruiti da un salvataggio (i centri non sono salvati): ogni centro parte
# dalla posizione di un individuo scelto a intervalli regolari, ogni individuo va al centro più
# vicino, poi ogni centro si sposta sul baricentro dei propri membri. Così i gruppetti ripartono
# da dove gli individui si trovano già, invece di essere attratti verso centri casuali lontani.
func _cluster_restored_individuals() -> void:
	if _clusters.is_empty() or _groups.is_empty():
		return

	var group_count: int = _groups.size()
	var cluster_count: int = _clusters.size()
	for c in range(cluster_count):
		_clusters[c].position = _groups[(c * group_count) / cluster_count].position

	var sums: Array[Vector2] = []
	sums.resize(cluster_count)
	sums.fill(Vector2.ZERO)
	var counts: Array[int] = []
	counts.resize(cluster_count)
	counts.fill(0)
	for individual in _groups:
		var best: int = 0
		var best_distance: float = INF
		for c in range(cluster_count):
			var distance: float = individual.position.distance_squared_to(_clusters[c].position)
			if distance < best_distance:
				best_distance = distance
				best = c
		individual.cluster_index = best
		sums[best] += individual.position
		counts[best] += 1

	for c in range(cluster_count):
		if counts[c] > 0:
			_clusters[c].position = sums[c] / float(counts[c])


# Ritorno al 2D dalla vista 3D: le trasformazioni saltate mentre la mappa era nascosta si riscrivono subito.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree() and _multimesh != null:
		for i in range(mini(_groups.size(), _multimesh.instance_count)):
			_write_instance_transform(i, _groups[i])


func _refresh_instances() -> void:
	_multimesh.instance_count = _groups.size()
	for i in range(_groups.size()):
		_write_instance_transform(i, _groups[i])


# Numero di centri per la popolazione (formula: ceil(popolazione/max_individuals_per_cluster), mai
# più degli individui). Nuovi centri in coda in posizione casuale; i centri in eccesso vengono tolti
# dalla coda — i loro membri restano "orfani" (cluster_index fuori range) finché
# _reassign_orphaned_individuals non li riassegna. Nessun altro individuo cambia centro.
func _sync_cluster_count(total_population: int) -> void:
	if total_population <= 0:
		_clusters.clear()
		return

	var num_clusters: int = clampi(ceili(float(total_population) / max_individuals_per_cluster), 1, total_population)
	while _clusters.size() < num_clusters:
		var cluster := _make_random_group()
		cluster.position = _random_cluster_position()
		_clusters.append(cluster)
	if _clusters.size() > num_clusters:
		_clusters.resize(num_clusters)


# Riassegna SOLO gli individui senza un centro valido (il loro centro è stato rimosso), ciascuno al
# centro meno popolato. Chi ha già un centro valido non viene mai toccato.
func _reassign_orphaned_individuals() -> void:
	if _clusters.is_empty():
		return
	var counts := _cluster_member_counts()
	for individual in _groups:
		if individual.cluster_index >= 0 and individual.cluster_index < _clusters.size():
			continue
		var cluster_index := _least_filled_cluster(counts)
		counts[cluster_index] += 1
		individual.cluster_index = cluster_index


func _cluster_member_counts() -> Array[int]:
	var counts: Array[int] = []
	counts.resize(_clusters.size())
	counts.fill(0)
	for individual in _groups:
		if individual.cluster_index >= 0 and individual.cluster_index < counts.size():
			counts[individual.cluster_index] += 1
	return counts


# A parità di membri vince l'indice più basso.
func _least_filled_cluster(counts: Array[int]) -> int:
	var best: int = 0
	for i in range(1, counts.size()):
		if counts[i] < counts[best]:
			best = i
	return best


# Nuovo individuo: id progressivo mai riassegnato (vedi _next_individual_id), specie di questo
# renderer, centro assegnato UNA volta qui e poi fisso (cambia solo se quel centro viene rimosso),
# posizione casuale DENTRO il raggio di comfort del proprio centro (distribuzione uniforme sul
# disco, limitata ai bordi della macrocella) — nasce già nel suo gruppetto.
func _make_individual(age_band: GameTypes.AgeBand, cluster_index: int) -> AnimalVisualGroup:
	var individual := _make_random_group(age_band)
	individual.id = _next_individual_id
	_next_individual_id += 1
	individual.species_name = species_name
	individual.cluster_index = cluster_index
	individual.position = _random_point_near_cluster(cluster_index)
	individual.health = _max_health_for(age_band)
	individual.macro_coords = macro_coords
	_live_individuals[individual.id] = individual
	_live_individual_renderers[individual.id] = self
	return individual


# --- Registro degli individui vivi (2026-09-26, caccia step 2) — vedi _live_individuals ---

# L'individuo animale con questo id, se esiste ancora in una cella viva; null altrimenti (rimosso dalla
# riconciliazione con la popolazione, cella disattivata, mai esistito).
static func find_live_individual(individual_id: int) -> AnimalVisualGroup:
	return _live_individuals.get(individual_id, null)


# true se l'individuo vivo con questo id è in vista (2026-09-26, caccia — preda persa di vista): lo stesso
# test della nebbia di guerra con cui il renderer decide se disegnarlo (_is_visible_now, cioè
# FogOfWarRenderer.is_animal_visible_at), NON il pulsante che nasconde gli animali (are_animals_shown):
# quella è una preferenza di visualizzazione e non deve chiudere una caccia. false se l'individuo non
# esiste più.
static func is_live_individual_in_sight(individual_id: int) -> bool:
	var individual: AnimalVisualGroup = _live_individuals.get(individual_id, null)
	var renderer = _live_individual_renderers.get(individual_id, null)
	if individual == null or renderer == null or not is_instance_valid(renderer):
		return false
	return renderer._is_visible_now(individual.position)


# Rimuove UN individuo preciso (2026-09-26, caccia — la preda uccisa): proprio quello, non uno scelto a
# caso dalla riconciliazione con la popolazione. Il chiamante (GameScene._on_prey_killed) cala anche la
# popolazione del gruppo di uno nella stessa fascia, così la riconciliazione successiva trova già il
# conto giusto. Ritorna true se l'individuo c'era.
func remove_individual(individual_id: int) -> bool:
	if get_individual_by_id(individual_id) == null:
		return false
	_remove_individuals_by_id({individual_id: true})
	_refresh_instances()
	return true


func _unregister_all_individuals() -> void:
	for individual in _groups:
		_live_individuals.erase(individual.id)
		_live_individual_renderers.erase(individual.id)


# Renderer distrutto (cella disattivata, cambio scena): i suoi individui smettono di esistere.
func _exit_tree() -> void:
	_unregister_all_individuals()
	_live_renderers.erase(self)


# Salute massima di un individuo di questa specie nella fascia d'età data (2026-09-26, caccia step 1):
# AnimalRules.max_health dell'adulto × size_multiplier_by_age[fascia], stessa scala per età già usata
# per la taglia visiva e per le calorie di preda. Fascia fuori range = scala 1.0.
func _max_health_for(age_band: GameTypes.AgeBand) -> float:
	var age_scale: float = 1.0
	if age_band >= 0 and age_band < size_multiplier_by_age.size():
		age_scale = float(size_multiplier_by_age[age_band])
	return _adult_max_health * age_scale


# Fattore di velocità del ferito (vedi WOUNDED_SPEED_MIN). Salute massima 0 (specie senza salute) = sano.
func _wounded_speed_factor(group: AnimalVisualGroup) -> float:
	var max_health := _max_health_for(group.age_band)
	if max_health <= 0.0:
		return 1.0
	return WOUNDED_SPEED_MIN + (1.0 - WOUNDED_SPEED_MIN) * clampf(group.health / max_health, 0.0, 1.0)


func _random_point_near_cluster(cluster_index: int) -> Vector2:
	var center: Vector2 = _clusters[cluster_index].position
	var offset := Vector2.RIGHT.rotated(randf_range(0.0, TAU)) * cluster_comfort_radius * sqrt(randf())
	var point := center + offset
	return Vector2(clampf(point.x, 0.0, World.WIDTH), clampf(point.y, 0.0, World.HEIGHT))


# Istanza con posizione/direzione/fase casuali e NESSUNA identità (id 0) — usata così com'è per i
# centri-cluster invisibili, e come base da _make_individual per gli individui veri.
func _make_random_group(age_band: GameTypes.AgeBand = GameTypes.AgeBand.ADULT) -> AnimalVisualGroup:
	var position := Vector2(randf_range(0.0, World.WIDTH), randf_range(0.0, World.HEIGHT))
	var direction := Vector2.RIGHT.rotated(randf_range(0.0, TAU))
	var group := AnimalVisualGroup.new(position, direction)
	group.age_band = age_band
	_randomize_group_phase(group)
	return group


# Stato/timer iniziale scelto a caso (non "tutti freschi in MOVING") così un gruppo appena
# creato — sia all'apertura della scena, sia aggiunto a metà sessione da una popolazione che
# cresce — non risulta sincronizzato con quelli già esistenti. Irrilevante per i centri-cluster
# (che ignorano questi campi), ma innocuo lasciarlo girare anche per loro.
func _randomize_group_phase(group: AnimalVisualGroup) -> void:
	if randf() < 0.5:
		group.macro_phase = AnimalVisualGroup.MacroPhase.MOVING
		group.macro_phase_timer = randf_range(movement_phase_duration_min, movement_phase_duration_max)
		if randf() < 0.5:
			group.micro_phase = AnimalVisualGroup.MicroPhase.HOPPING
			group.micro_phase_timer = randf_range(hop_duration_min, hop_duration_max)
		else:
			group.micro_phase = AnimalVisualGroup.MicroPhase.HOP_PAUSE
			group.micro_phase_timer = randf_range(hop_pause_min, hop_pause_max)
	else:
		group.macro_phase = AnimalVisualGroup.MacroPhase.RESTING
		group.macro_phase_timer = randf_range(rest_phase_duration_min, rest_phase_duration_max)


# Avanza la macchina a stati a due livelli di un gruppo di un frame. Chiamata sempre (anche
# quando il gruppo non si muove), così i timer procedono indipendentemente dal fatto che questo
# frame produca o meno uno spostamento — vedi _process per la regola che decide il movimento.
func _update_group_phase(group: AnimalVisualGroup, delta: float) -> void:
	group.macro_phase_timer -= delta
	if group.macro_phase == AnimalVisualGroup.MacroPhase.MOVING:
		group.micro_phase_timer -= delta
		if group.micro_phase_timer <= 0.0:
			if group.micro_phase == AnimalVisualGroup.MicroPhase.HOPPING:
				group.micro_phase = AnimalVisualGroup.MicroPhase.HOP_PAUSE
				group.micro_phase_timer = randf_range(hop_pause_min, hop_pause_max)
			else:
				group.micro_phase = AnimalVisualGroup.MicroPhase.HOPPING
				group.micro_phase_timer = randf_range(hop_duration_min, hop_duration_max)
				_apply_avoidance_on_hop(group)
		if group.macro_phase_timer <= 0.0:
			# Rimasto indietro: non si ferma finché non raggiunge il suo gruppetto (vedi _is_behind_cluster).
			if _is_behind_cluster(group):
				group.macro_phase_timer = randf_range(movement_phase_duration_min, movement_phase_duration_max)
			else:
				group.macro_phase = AnimalVisualGroup.MacroPhase.RESTING
				group.macro_phase_timer = randf_range(rest_phase_duration_min, rest_phase_duration_max)
	else:
		if group.macro_phase_timer <= 0.0 or _is_behind_cluster(group):
			group.macro_phase = AnimalVisualGroup.MacroPhase.MOVING
			group.macro_phase_timer = randf_range(movement_phase_duration_min, movement_phase_duration_max)
			group.running_phase = randf() < run_phase_chance
			group.micro_phase = AnimalVisualGroup.MicroPhase.HOPPING
			group.micro_phase_timer = randf_range(hop_duration_min, hop_duration_max)
			_apply_avoidance_on_hop(group)


# Individuo oltre cluster_comfort_radius dal centro del suo gruppetto (2026-11-14, richiesta utente — fosse con pali):
# non riposa e cammina finché non lo raggiunge. Le prede grosse riposano 2-4 giorni e camminano poche ore, mentre il
# centro scorre di continuo: senza questa regola il centro se ne andava e il gruppetto vero restava fermo.
# Spinta verso le fosse (2026-11-14): l'animale in `position` si vede (fuori dalla nebbia, stesso test del disegno).
func is_position_visible(position: Vector2) -> bool:
	return _is_visible_now(position)


# Spinta verso le fosse (2026-11-14, richiesta utente — PitDriveService): centro del gruppetto più vicino a `point`
# (microcelle locali), Vector2.INF se la mandria non ha gruppetti.
func nearest_cluster_center(point: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_distance := INF
	for cluster in _clusters:
		var distance: float = (cluster as AnimalVisualGroup).position.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = (cluster as AnimalVisualGroup).position
	return best


# Spinta: gli animali entro `radius` da `herd_point` corrono tutti verso `toward` (la direzione dal centro del gruppetto
# alla fossa, con un piccolo scarto per ognuno), con la stessa fuga di trigger_flee ma lunga quanto serve ad arrivarci
# più DRIVE_OVERSHOOT microcelle (al massimo DRIVE_MAX_DAYS). Restituisce quanti sono partiti.
const DRIVE_JITTER_RADIANS: float = 0.12
const DRIVE_OVERSHOOT: float = 4.0
const DRIVE_MAX_DAYS: float = 1.0

func start_drive(herd_point: Vector2, toward: Vector2, radius: float) -> int:
	var heading := toward - herd_point
	if heading.length_squared() < 0.000001 or hop_speed <= 0.0:
		return 0
	heading = heading.normalized()
	var radius_sq := radius * radius
	var started := 0
	for group in _groups:
		if group.position.distance_squared_to(herd_point) > radius_sq:
			continue
		var run_length := maxf(group.position.distance_to(toward), 1.0) + DRIVE_OVERSHOOT
		group.flee_direction = heading.rotated(randf_range(-DRIVE_JITTER_RADIANS, DRIVE_JITTER_RADIANS))
		group.direction = group.flee_direction
		group.flee_timer = minf(run_length / hop_speed, DRIVE_MAX_DAYS)
		started += 1
	return started


func _check_pit_fall(group: AnimalVisualGroup) -> void:
	# Un tiro per passaggio sulla fossa (2026-11-14, bordo 3×3): si ricorda la fossa che si sta attraversando, non la
	# microcella, così attraversare il bordo non dà un tiro per ogni microcella; uscendone si azzera.
	var lot := Vector2i(group.position.floor())
	var pit: Vector2i = pit_lots.get(lot, Vector2i(-1, -1))
	if _pit_last_lot.get(group.id, Vector2i(-1, -1)) == pit:
		return
	_pit_last_lot[group.id] = pit
	if pit != Vector2i(-1, -1) and pit_fall_test.is_valid() and bool(pit_fall_test.call(self, group, pit)):
		_fallen_ids[group.id] = true


# Rientro bloccato (2026-11-19, richiesta utente — coniglio che girava su se stesso contro le rocce): il centro del
# gruppetto non urta niente e può stare oltre un ostacolo; l'individuo rimasto indietro tirava dritto verso di lui e la
# collisione lo teneva fermo per sempre. Stesso rimedio del GO_TO (_check_go_to_progress): se mentre è indietro si
# avvicina al centro di meno di GO_TO_BLOCKED_PROGRESS_RATIO del balzo per GO_TO_BLOCKED_HOPS balzi interi, segue un
# percorso (PathfindingService.plan_waypoints, prima dal centro della sua microcella) finché non è di nuovo vicino.
func _steer_wander_detour(group: AnimalVisualGroup) -> void:
	if group.wander_detour.is_empty():
		return
	if not _is_behind_cluster(group):
		group.wander_detour.clear()
		return
	while not group.wander_detour.is_empty() \
			and group.position.distance_to(group.wander_detour[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		group.wander_detour.pop_front()
	if group.wander_detour.is_empty():
		return
	var to_point := group.wander_detour[0] - group.position
	if to_point.length_squared() > 0.000001:
		group.direction = to_point.normalized()


func _check_wander_progress(group: AnimalVisualGroup, from_position: Vector2, step: float, delta: float) -> void:
	if step <= 0.0 or group.wander_roam_timer > 0.0 or not _is_behind_cluster(group):
		group.wander_stuck_time = 0.0
		return
	var center: Vector2 = (_clusters[group.cluster_index] as AnimalVisualGroup).position
	var goal: Vector2 = group.wander_detour[0] if not group.wander_detour.is_empty() else center
	if from_position.distance_to(goal) - group.position.distance_to(goal) >= step * GO_TO_BLOCKED_PROGRESS_RATIO:
		group.wander_stuck_time = 0.0
		return
	group.wander_stuck_time += delta
	if group.wander_stuck_time < hop_duration_max * GO_TO_BLOCKED_HOPS:
		return
	group.wander_stuck_time = 0.0
	# Fermo anche sul percorso (punto non raggiungibile in linea retta): salta quel punto e prova il successivo.
	if not group.wander_detour.is_empty():
		group.wander_detour.pop_front()
		return
	var route: Variant = _wander_route_to(group, center)
	if route == null:
		_rejoin_reachable_cluster(group)
		return
	_start_wander_detour(group, route)
	if DebugLogging.ENABLED and DebugLogging.SHOW_ANIMAL_GO_TO_LOGS:
		print("[ANIMAL WANDER] corpo %d fermo in %s lontano dal suo gruppetto: aggira l'ostacolo (%d punti)." % [
			group.id, Vector2i(group.position.floor()), group.wander_detour.size()])


# Percorso di aggiramento verso `goal` per chi gironzola (2026-12-13, richiesta utente — conigli incastrati contro la
# zona degli edifici e il vallo), oppure null se chi gironzola non ci arriva. Prima il percorso era sulla griglia
# normale e passava dentro la zona degli edifici, che per chi gironzola è un muro (_is_wander_blocked): ora usa la
# griglia delle mandrie (_get_herd_zone_grid, zona più cara). Irraggiungibile se la meta è in un'altra regione
# (plan_waypoints l'ha spostata), se un punto del percorso cade nella zona, o se senza punti la linea dritta è bloccata.
func _wander_route_to(group: AnimalVisualGroup, goal: Vector2) -> Variant:
	var plan := PathfindingService.plan_waypoints(macro_coords, group.position, goal, _get_herd_zone_grid())
	if bool(plan["redirected"]):
		return null
	var route: Array[Vector2] = []
	route.assign(plan["path"])
	for point in route:
		if _is_wander_blocked(Vector2i(point.floor())):
			return null
	if route.is_empty() and not _is_straight_wander_free(group.position, goal):
		return null
	return route


# true se la linea dritta da `from` a `to` non entra in microcelle bloccate per chi gironzola (passi di mezza microcella).
func _is_straight_wander_free(from: Vector2, to: Vector2) -> bool:
	var from_cell := Vector2i(from.floor())
	var samples := ceili(from.distance_to(to) / 0.5)
	for i in range(1, samples + 1):
		var microcell := Vector2i(from.lerp(to, float(i) / samples).floor())
		if microcell != from_cell and _is_wander_blocked(microcell):
			return false
	return true


func _start_wander_detour(group: AnimalVisualGroup, route: Array[Vector2]) -> void:
	group.wander_detour.assign(route)
	group.wander_detour.push_front(group.position.floor() + Vector2(0.5, 0.5))


# Il centro del suo gruppetto è irraggiungibile (oltre il vallo, dietro il villaggio): passa al gruppetto raggiungibile
# più vicino, provandone al massimo WANDER_REJOIN_MAX_TRIES in ordine di distanza; se nessuno va bene, gironzola libero
# per WANDER_ROAM_DAYS senza il richiamo del centro, poi riprova da sé.
const WANDER_REJOIN_MAX_TRIES: int = 4
const WANDER_ROAM_DAYS: float = 2.0


func _rejoin_reachable_cluster(group: AnimalVisualGroup) -> void:
	var order: Array[int] = []
	for c in range(_clusters.size()):
		if c != group.cluster_index:
			order.append(c)
	order.sort_custom(func(a: int, b: int) -> bool:
		return group.position.distance_squared_to(_clusters[a].position) < group.position.distance_squared_to(_clusters[b].position))
	for i in range(mini(order.size(), WANDER_REJOIN_MAX_TRIES)):
		var route: Variant = _wander_route_to(group, (_clusters[order[i]] as AnimalVisualGroup).position)
		if route == null:
			continue
		group.cluster_index = order[i]
		_start_wander_detour(group, route)
		if DebugLogging.ENABLED and DebugLogging.SHOW_ANIMAL_GO_TO_LOGS:
			print("[ANIMAL WANDER] corpo %d in %s: gruppetto irraggiungibile, passa al gruppetto %d." % [
				group.id, Vector2i(group.position.floor()), order[i]])
		return
	group.wander_detour.clear()
	group.wander_roam_timer = WANDER_ROAM_DAYS
	if DebugLogging.ENABLED and DebugLogging.SHOW_ANIMAL_GO_TO_LOGS:
		print("[ANIMAL WANDER] corpo %d in %s: nessun gruppetto raggiungibile, gironzola libero." % [
			group.id, Vector2i(group.position.floor())])


func _is_behind_cluster(group: AnimalVisualGroup) -> bool:
	if _clusters.is_empty() or group.cluster_index < 0 or group.cluster_index >= _clusters.size():
		return false
	var center: Vector2 = (_clusters[group.cluster_index] as AnimalVisualGroup).position
	return group.position.distance_squared_to(center) > cluster_comfort_radius * cluster_comfort_radius


# Livello 1: movimento casuale semplice, non un vero sistema di IA. I cluster (centri invisibili)
# vagano in modo continuo (deriva + rimbalzo, come sempre); i gruppi disegnati invece si
# muovono a balzi (vedi _update_group_phase) — deriva della direzione e attrazione verso il
# cluster restano sempre attive anche da fermi, solo l'avanzamento è gated dalla fase HOPPING.
func _process(real_delta: float) -> void:
	# Anello di selezione (vedi _draw): ridisegnato a ogni frame finché c'è una selezione, così segue
	# l'individuo che si muove e sparisce da solo se l'individuo non esiste più o non è più visibile.
	if _selected_individual_id > 0:
		queue_redraw()
	if not _configured or _groups.is_empty():
		return
	if clock != null and not clock.is_playing:
		# In pausa nessuno si muove, ma la visibilità fog of war può cambiare comunque (es. un
		# edificio piazzato a gioco fermo): le trasformazioni si riscrivono lo stesso, così il
		# filtro di visibilità resta per-frame anche qui.
		if visibility_test.is_valid():
			for i in range(_groups.size()):
				_write_instance_transform(i, _groups[i])
		return

	# Tempo di gioco (2026-09-25): tutto il movimento sotto — spostamenti, deriva della direzione,
	# guinzaglio e timer delle fasi (_update_group_phase) — usa la frazione di giorno di gioco
	# trascorsa in questo frame, come HumanIndividualMovementService per gli umani: la velocità degli
	# animali rispetto a un umano non cambia con la velocità di gioco (1x/2x/4x/8x).
	var delta := _game_day_delta(real_delta)
	var timing_start_usec: int = Time.get_ticks_usec() if _is_timing_enabled() else 0

	# Disagio (comportamento step 2): controllo periodico, non a ogni frame — vedi _run_disturbance_check.
	_behavior_check_timer -= real_delta
	if _behavior_check_timer <= 0.0:
		_behavior_check_timer += BEHAVIOR_CHECK_INTERVAL_SEC
		var check_start_usec: int = Time.get_ticks_usec() if _is_timing_enabled() else 0
		_run_disturbance_check()
		if _is_timing_enabled():
			_timing_check_usec += Time.get_ticks_usec() - check_start_usec

	# I cluster avanzano per primi (stessa logica di sempre) così i gruppi, elaborati subito
	# dopo, tirano verso il centro già aggiornato di questo frame invece che verso quello vecchio.
	var habits := _step_habits(delta)
	for c in range(_clusters.size()):
		var cluster: AnimalVisualGroup = _clusters[c]
		# Mete abituali: in cammino lungo il percorso (che già gira attorno agli edifici), senza le spinte fuori dalle zone.
		if habits and _habit_walking and not _habit_arrived[c]:
			_move_cluster_on_leg(c, cluster, delta)
			_bounce_at_bounds(cluster)
			continue
		cluster.direction = cluster.direction.rotated(randf_range(-turn_rate, turn_rate) * delta)
		# In sosta a una meta: vaga come sempre, ma non oltre HABIT_DWELL_RADIUS dal suo punto.
		if habits:
			_leash_cluster_to_habit(c, cluster, delta)
		_apply_cluster_avoidance(cluster, delta)
		# Centri dei gruppetti senza collisione (2026-09-27): solo i singoli individui scorrono lungo gli ostacoli.
		# Verso l'uscita solo quando le mete di passaggio sono finite (in sosta tirerebbe contro il richiamo alla meta).
		if not habits and herd_exit_side != Vector2i.ZERO and not _herd_leaving:
			cluster.direction = cluster.direction.slerp(Vector2(herd_exit_side), clampf(HERD_HEADING_STEER_RATE * delta, 0.0, 1.0)).normalized()
		cluster.position += cluster.direction * move_speed * delta
		_push_cluster_out_of_buildings(cluster, delta)
		_push_cluster_out_of_rects(cluster, delta)
		_bounce_at_bounds(cluster)
	# Bordo d'uscita: solo dopo le mete di passaggio (un abbeveratoio vicino al bordo non deve farla uscire prima di bere).
	if not habits:
		_check_herd_exit()

	for i in range(_groups.size()):
		var group: AnimalVisualGroup = _groups[i]
		# Fuga (comportamento step 2): corsa dritta a hop_speed, senza pause, finché dura il timer. Le fasi
		# di balzo restano ferme durante la fuga e riprendono da dove erano.
		if group.flee_timer > 0.0:
			group.flee_timer -= delta
			group.direction = group.flee_direction
			_move_with_collision(group, group.direction * hop_speed * _wounded_speed_factor(group) * delta)
			group.flee_direction = group.direction
			if not pit_lots.is_empty():
				_check_pit_fall(group)
			_write_instance_transform(i, group)
			continue
		if group.behavior != AnimalVisualGroup.Behavior.WANDER:
			_step_behavior(group, delta)
			_write_instance_transform(i, group)
			continue
		# Senza uscita raggiungibile (wander_roam_timer, vedi _walk_out_of_building_zone) gironzola dentro la zona.
		var in_zone := _is_in_building_zone(Vector2i(group.position.floor()))
		if in_zone and group.wander_roam_timer <= 0.0:
			_walk_out_of_building_zone(group, delta)
			_write_instance_transform(i, group)
			continue
		group.zone_exit_planned = false
		group.direction = group.direction.rotated(randf_range(-turn_rate, turn_rate) * delta)
		if group.wander_roam_timer > 0.0:
			group.wander_roam_timer -= delta
		else:
			_apply_cluster_attraction(group, delta)
		# Il disagio dei singoli individui non agisce qui a ogni frame: piega la direzione solo all'inizio di
		# ogni balzo, dentro _update_group_phase (_apply_avoidance_on_hop).
		_update_group_phase(group, delta)
		_steer_wander_detour(group)
		if group.macro_phase == AnimalVisualGroup.MacroPhase.MOVING and group.micro_phase == AnimalVisualGroup.MicroPhase.HOPPING:
			var gait_speed := hop_speed if group.running_phase else hop_speed * walk_speed_fraction
			var step := gait_speed * _wounded_speed_factor(group) * delta
			var from_position := group.position
			_move_with_collision(group, group.direction * step, not in_zone)
			_check_wander_progress(group, from_position, step, delta)
		_write_instance_transform(i, group)

	# Caduti in una fossa: tolti come gli usciti dal bordo.
	if not _fallen_ids.is_empty():
		for fallen_id in _fallen_ids:
			_pit_last_lot.erase(fallen_id)
		_herd_exited_ids.merge(_fallen_ids)
		_fallen_ids = {}
	# Usciti dal bordo: tolti dopo il giro, che scorre _groups per indice.
	if not _herd_exited_ids.is_empty():
		_remove_individuals_by_id(_herd_exited_ids)
		_herd_exited_ids = {}
		_refresh_instances()

	if _is_timing_enabled():
		_record_process_timing(Time.get_ticks_usec() - timing_start_usec)


# --- Mete abituali (2026-11-14, richiesta utente — mandrie che passano sempre dagli stessi posti, passo 1) ---
# Le mete (punti in microcelle, con quanto fermarsi) le sceglie HerdHabitService una volta per renderer; qui solo il
# cammino. Tutta la mandria va alla stessa meta: ogni centro di gruppetto pianifica UN percorso a inizio tratto (la griglia
# delle mandrie, che gira attorno agli edifici) verso la meta più un piccolo scarto suo, e lo segue a move_speed (lo stesso
# vagare lento di sempre, ora con una direzione). Quando sono arrivati tutti, o è scaduto il tempo del tratto, la mandria
# sosta: i centri vagano come prima ma restano entro HABIT_DWELL_RADIUS dal loro punto. Finita la sosta, meta successiva.
# Di passaggio (herd_exit_side, 2026-11-15 — quasi tutte le mandrie attraversano la cella): un giro solo, un pascolo e
# l'acqua nell'ordine più comodo verso l'uscita, poi l'uscita come prima; il bordo d'uscita conta solo dopo. Ferme
# mentre la mandria esce (_herd_leaving).
# Gli individui non cambiano: seguono il loro centro col guinzaglio, come sempre.
const HABIT_ARRIVE_DISTANCE: float = 2.0
const HABIT_CLUSTER_SPREAD: float = 3.0
const HABIT_DWELL_RADIUS: float = 8.0
# Tempo massimo di un tratto: quello che servirebbe in linea retta × HABIT_LEG_TIME_FACTOR, più HABIT_LEG_SLACK_DAYS.
const HABIT_LEG_TIME_FACTOR: float = 2.0
const HABIT_LEG_SLACK_DAYS: float = 3.0
# Forza del richiamo verso il punto di sosta oltre HABIT_DWELL_RADIUS (come cluster_attraction_strength degli individui).
const HABIT_DWELL_PULL: float = 4.0

var _habit_goals: Array = []
var _habit_index: int = -1
var _habit_walking: bool = false
var _habit_targets: Array[Vector2] = []
var _habit_paths: Array = []
var _habit_arrived: Array[bool] = []
var _habit_timer: float = 0.0
var _habit_leg_elapsed: float = 0.0
# Di passaggio: lato d'uscita per cui è fatta la coda, mete ancora da fare, coda finita (si va all'uscita).
var _habit_crossing_side: Vector2i = Vector2i.ZERO
var _habit_crossing_queue: Array[int] = []
var _habit_crossing_done: bool = false


func has_habit_goals() -> bool:
	return not _habit_goals.is_empty()


func is_big_prey() -> bool:
	return _is_big_prey


# Mete scelte da HerdHabitService: [{"kind": String, "point": Vector2, "dwell": Vector2(min, max) giorni}]. Si parte
# dalla più vicina al primo giro di _step_habits.
func set_habit_goals(goals: Array) -> void:
	_habit_goals = goals
	_habit_index = -1
	_habit_walking = false
	_habit_crossing_side = Vector2i.ZERO
	_habit_crossing_done = false
	_habit_crossing_queue.clear()


# Edifici da cui i centri dei gruppetti stanno lontani, letti adesso (per chi sceglie le mete).
func get_cluster_avoid_buildings_now() -> Array:
	_refresh_building_zone()
	return _cluster_avoid_buildings


func cluster_building_avoid_distance() -> float:
	return _cluster_building_avoid_distance()


func is_wander_blocked_at(microcell: Vector2i) -> bool:
	return _is_wander_blocked(microcell)


# Un giro per frame, prima dei centri: true se le mete guidano i centri in questo frame.
func _step_habits(delta: float) -> bool:
	if _habit_goals.is_empty() or _clusters.is_empty() or _herd_leaving:
		if _habit_index >= 0:
			_habit_log("mete sospese (la mandria lascia la cella)")
		_habit_index = -1
		_habit_walking = false
		return false
	# Di passaggio (lato d'uscita): un giro solo dalle mete che ha sulla strada, poi l'uscita come prima. Senza lato
	# d'uscita (nessuna cella accanto adatta): il giro continuo pascolo → acqua → pascolo...
	if herd_exit_side != _habit_crossing_side:
		_habit_crossing_side = herd_exit_side
		_habit_index = -1
		_habit_walking = false
		_habit_crossing_done = false
		_habit_crossing_queue.clear()
		if herd_exit_side != Vector2i.ZERO:
			_habit_crossing_queue = _plan_crossing_goals()
			var names: Array[String] = []
			for i in _habit_crossing_queue:
				names.append("%s %s" % [_habit_goals[i]["kind"], str(Vector2i(_habit_goals[i]["point"]))])
			_habit_log("di passaggio verso %s, passa da: %s" % [str(herd_exit_side),
				", ".join(names) if not names.is_empty() else "nessuna meta sulla strada"])
	if _habit_crossing_side != Vector2i.ZERO and _habit_crossing_done:
		return false
	if _habit_index < 0:
		return _next_habit_leg()
	# Un gruppetto in più o in meno (nascite, morti): il tratto riparte con i centri di adesso.
	if _habit_targets.size() != _clusters.size():
		if _habit_walking:
			_start_habit_leg(_habit_index)
		else:
			_set_habit_targets()
	if _habit_walking:
		_habit_leg_elapsed += delta
		_habit_timer -= delta
		var arrived := 0
		for flag in _habit_arrived:
			if flag:
				arrived += 1
		if arrived == _habit_arrived.size() or _habit_timer <= 0.0:
			var goal: Dictionary = _habit_goals[_habit_index]
			var dwell: Vector2 = goal["dwell"]
			_habit_walking = false
			_habit_timer = randf_range(dwell.x, dwell.y)
			_habit_log("arrivata a %s %s in %.1f giorni (%d gruppetti su %d%s), resta %.1f giorni" % [goal["kind"],
				str(Vector2i(goal["point"])), _habit_leg_elapsed, arrived, _habit_arrived.size(),
				"" if arrived == _habit_arrived.size() else ", tempo scaduto", _habit_timer])
	else:
		_habit_timer -= delta
		if _habit_timer <= 0.0:
			return _next_habit_leg()
	return true


# Tratto successivo: di passaggio la prossima meta in coda (finita la coda, verso l'uscita: false); sennò la meta dopo
# nel giro (la più vicina al primo tratto).
func _next_habit_leg() -> bool:
	if _habit_crossing_side != Vector2i.ZERO:
		if _habit_crossing_queue.is_empty():
			_habit_crossing_done = true
			_habit_index = -1
			_habit_walking = false
			_habit_log("riprende l'uscita verso %s" % str(_habit_crossing_side))
			return false
		_start_habit_leg(_habit_crossing_queue.pop_front())
		return true
	_start_habit_leg(_nearest_habit_goal() if _habit_index < 0 else (_habit_index + 1) % _habit_goals.size())
	return true


# Mete del passaggio: un pascolo e l'acqua (se ci sono), nell'ordine che allunga meno la strada fino al bordo d'uscita.
# Anche se stanno indietro rispetto all'uscita (2026-11-15, richiesta utente): chi attraversa passa sempre dal pascolo,
# facendo la deviazione — nella cella del villaggio il pascolo è nell'anello attorno al centro (HerdHabitService).
func _plan_crossing_goals() -> Array[int]:
	var mean := _clusters_mean()
	var water := -1
	var pastures: Array[int] = []
	for i in range(_habit_goals.size()):
		if _habit_goals[i]["kind"] == "acqua":
			if water < 0:
				water = i
		else:
			pastures.append(i)
	var routes: Array = []
	for p in pastures:
		if water >= 0:
			routes.append([p, water])
			routes.append([water, p])
		else:
			routes.append([p])
	if routes.is_empty() and water >= 0:
		routes.append([water])
	var best: Array[int] = []
	var best_length := INF
	for route in routes:
		var length := 0.0
		var from := mean
		for i in route:
			var point: Vector2 = _habit_goals[i]["point"]
			length += from.distance_to(point)
			from = point
		length += _distance_to_exit_edge(from)
		if length < best_length:
			best_length = length
			best.assign(route)
	return best


func _distance_to_exit_edge(point: Vector2) -> float:
	match herd_exit_side:
		Vector2i(1, 0):
			return World.WIDTH - point.x
		Vector2i(-1, 0):
			return point.x
		Vector2i(0, 1):
			return World.HEIGHT - point.y
		Vector2i(0, -1):
			return point.y
	return 0.0


func _clusters_mean() -> Vector2:
	var mean := Vector2.ZERO
	for cluster in _clusters:
		mean += cluster.position
	return mean / float(_clusters.size())


func _nearest_habit_goal() -> int:
	var mean := _clusters_mean()
	var best := 0
	for i in range(1, _habit_goals.size()):
		if mean.distance_to(_habit_goals[i]["point"]) < mean.distance_to(_habit_goals[best]["point"]):
			best = i
	return best


# Punto di ciascun centro attorno alla meta: sparsi in cerchio di HABIT_CLUSTER_SPREAD, sulla meta se lì è bloccato.
func _set_habit_targets() -> void:
	var goal_point: Vector2 = _habit_goals[_habit_index]["point"]
	_habit_targets.clear()
	for c in range(_clusters.size()):
		var target := goal_point
		if _clusters.size() > 1:
			target = _clamp_to_cell(goal_point + Vector2.from_angle(TAU * c / _clusters.size()) * HABIT_CLUSTER_SPREAD)
			if _is_wander_blocked(Vector2i(target.floor())):
				target = goal_point
		_habit_targets.append(target)


func _start_habit_leg(index: int) -> void:
	_habit_index = index
	_habit_walking = true
	_habit_leg_elapsed = 0.0
	_set_habit_targets()
	_refresh_building_zone()
	var zone_grid := _get_herd_zone_grid()
	_habit_paths.clear()
	_habit_arrived.clear()
	var longest := 0.0
	var waypoints := 0
	for c in range(_clusters.size()):
		var plan := PathfindingService.plan_waypoints(macro_coords, _clusters[c].position, _habit_targets[c], zone_grid)
		var path: Array[Vector2] = []
		path.assign(plan["path"])
		_habit_targets[c] = plan["target"]
		_habit_paths.append(path)
		_habit_arrived.append(false)
		longest = maxf(longest, _clusters[c].position.distance_to(_habit_targets[c]))
		waypoints += path.size()
	_release_herd_zone_grid_if_idle()
	var speed := maxf(move_speed, 0.1)
	_habit_timer = longest / speed * HABIT_LEG_TIME_FACTOR + HABIT_LEG_SLACK_DAYS
	var goal: Dictionary = _habit_goals[_habit_index]
	_habit_log("parte verso %s %s: %d gruppetti, il più lontano a %.0f, %d punti di percorso, al massimo %.1f giorni" % [
		goal["kind"], str(Vector2i(goal["point"])), _clusters.size(), longest, waypoints, _habit_timer])


# Un frame di cammino di un centro: verso il prossimo punto del percorso (o la sua meta), a move_speed, con il disagio
# per gli umani come sempre. Arrivato entro HABIT_ARRIVE_DISTANCE dalla sua meta, si ferma lì.
func _move_cluster_on_leg(c: int, cluster: AnimalVisualGroup, delta: float) -> void:
	var path: Array[Vector2] = _habit_paths[c]
	while not path.is_empty() and cluster.position.distance_to(path[0]) <= HABIT_ARRIVE_DISTANCE:
		path.pop_front()
	var goal: Vector2 = path[0] if not path.is_empty() else _habit_targets[c]
	var to_goal := goal - cluster.position
	var distance := to_goal.length()
	if path.is_empty() and distance <= HABIT_ARRIVE_DISTANCE:
		_habit_arrived[c] = true
		return
	if distance > 0.000001:
		cluster.direction = to_goal / distance
	_apply_cluster_avoidance(cluster, delta)
	cluster.position += cluster.direction * minf(move_speed * delta, distance)


func _leash_cluster_to_habit(c: int, cluster: AnimalVisualGroup, delta: float) -> void:
	if c >= _habit_targets.size():
		return
	var offset: Vector2 = cluster.position - _habit_targets[c]
	var distance := offset.length()
	if distance <= HABIT_DWELL_RADIUS:
		return
	var pull := clampf((distance - HABIT_DWELL_RADIUS) / HABIT_DWELL_RADIUS * HABIT_DWELL_PULL * delta, 0.0, 1.0)
	cluster.direction = cluster.direction.slerp(-offset / distance, pull).normalized()


func _habit_log(text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_HERD_HABIT_LOGS:
		print("[HERD] %s in %s: %s" % [species_name, str(macro_coords), text])


# Frazione di giorno di gioco corrispondente a `real_delta` secondi reali: dal clock se assegnato
# (0 in pausa, scala con la velocità di gioco), altrimenti come a velocità 1x — contesti senza
# GameClockController si muovono come prima di questa conversione.
func _game_day_delta(real_delta: float) -> float:
	if clock != null:
		return clock.get_game_day_delta(real_delta)
	return real_delta / GameClockController.SECONDS_PER_DAY_BY_SPEED[GameClockController.Speed.X1]


# Guinzaglio elastico verso il centro del proprio cluster: nessuna trazione entro
# cluster_comfort_radius (i gruppi possono vagare liberamente vicino al centro), oltre quella
# soglia la direzione viene reindirizzata gradualmente (slerp, pesato dallo sforamento) verso il
# centro — non un vero steering behavior, solo un bias sulla stessa deriva casuale di sempre.
func _apply_cluster_attraction(group: AnimalVisualGroup, delta: float) -> void:
	if _clusters.is_empty():
		return
	var cluster: AnimalVisualGroup = _clusters[group.cluster_index]
	var offset: Vector2 = group.position - cluster.position
	var distance: float = offset.length()
	if distance <= cluster_comfort_radius:
		return
	var pull_direction: Vector2 = -offset / distance
	var pull_strength: float = clamp((distance - cluster_comfort_radius) / cluster_comfort_radius, 0.0, 1.0)
	var pull_weight: float = clamp(pull_strength * cluster_attraction_strength * delta, 0.0, 1.0)
	group.direction = group.direction.slerp(pull_direction, pull_weight)


# Tendenza del disagio per un INDIVIDUO (vedi AnimalVisualGroup.avoid_direction/avoid_weight): all'inizio
# di ogni balzo la direzione ruota verso "via dall'umano" di una frazione pari a intensità ×
# avoidance_strength (della specie, default AVOID_BIAS_PER_HOP). Una volta per balzo, non a ogni frame: tra un balzo e l'altro la deriva casuale e il
# richiamo del gruppetto continuano ad agire, quindi al bordo del raggio (intensità ~0) il movimento resta
# quello casuale di sempre e la tendenza si fa netta solo da vicino. Mai un cambio di velocità o di pause.
func _apply_avoidance_on_hop(group: AnimalVisualGroup) -> void:
	if group.avoid_weight <= 0.0:
		return
	group.direction = group.direction.slerp(group.avoid_direction, clampf(group.avoid_weight * avoidance_strength, 0.0, 1.0))


# Spinta del disagio per un CENTRO-CLUSTER (moto continuo, senza balzi né pause): a ogni frame, debole
# (CLUSTER_AVOID_STEER_RATE), così il gruppetto si sposta con calma senza trascinare gli animali in linea retta.
func _apply_cluster_avoidance(cluster: AnimalVisualGroup, delta: float) -> void:
	if cluster.avoid_weight <= 0.0 or CLUSTER_AVOID_STEER_RATE <= 0.0:
		return
	cluster.direction = cluster.direction.slerp(cluster.avoid_direction, clampf(cluster.avoid_weight * CLUSTER_AVOID_STEER_RATE * delta, 0.0, 1.0))


# Controllo del disagio: UNA chiamata a disturbance_source per le posizioni di umani ed edifici, poi
# per ogni individuo e centro-cluster una direzione di allontanamento. Senza sorgenti (nessun umano né
# edificio in portata) azzera il disagio di tutti e non calcola altro.
func _run_disturbance_check() -> void:
	var humans: Array = []
	var buildings: Array = []
	_cluster_avoid_buildings = []
	if disturbance_source.is_valid():
		var sources: Dictionary = disturbance_source.call()
		humans = sources.get("humans", [])
		buildings = sources.get("buildings", [])
		_cluster_avoid_buildings = sources.get("cluster_buildings", [])
	if discomfort_radius <= 0.0:
		humans = []
	if building_avoidance_radius <= 0.0:
		buildings = []
		_cluster_avoid_buildings = []
	_update_building_zone()
	var no_sources := humans.is_empty() and buildings.is_empty()
	for group in _groups:
		_evaluate_avoidance(group, humans, buildings, no_sources)
	# Centri dei gruppetti (2026-10-02): la spinta debole resta solo per gli umani; dagli edifici li allontana
	# _push_cluster_out_of_buildings.
	for cluster in _clusters:
		_evaluate_avoidance(cluster, humans, [], humans.is_empty())


# Ricostruisce la griglia del raggio vero se gli edifici sono cambiati. Stessi edifici dei centri dei gruppetti (MOVEMENT
# esclusi): sentieri e terra battuta non fanno da muro. Una microcella è nella zona se il suo centro è entro il raggio.
func _update_building_zone() -> void:
	if _cluster_avoid_buildings == _building_zone_sources:
		return
	_building_zone_sources = _cluster_avoid_buildings
	_building_zone_revision += 1
	if _cluster_avoid_buildings.is_empty():
		_building_zone = PackedByteArray()
		return
	_building_zone.resize(World.WIDTH * World.HEIGHT)
	_building_zone.fill(0)
	var radius_sq := building_avoidance_radius * building_avoidance_radius
	for building_position: Vector2 in _cluster_avoid_buildings:
		var first := Vector2i((building_position - Vector2.ONE * building_avoidance_radius).floor())
		var last := Vector2i((building_position + Vector2.ONE * building_avoidance_radius).floor())
		for y in range(maxi(first.y, 0), mini(last.y, World.HEIGHT - 1) + 1):
			for x in range(maxi(first.x, 0), mini(last.x, World.WIDTH - 1) + 1):
				if (Vector2(x, y) + Vector2(0.5, 0.5)).distance_squared_to(building_position) <= radius_sq:
					_building_zone[y * World.WIDTH + x] = 1


# Zona letta subito: un renderer appena creato per una mandria che arriva non ha ancora fatto il primo controllo periodico.
func _refresh_building_zone() -> void:
	if building_avoidance_radius <= 0.0 or not disturbance_source.is_valid():
		return
	_cluster_avoid_buildings = (disturbance_source.call() as Dictionary).get("cluster_buildings", [])
	_update_building_zone()


# Griglia dei percorsi con la zona attuale, rifatta se è cambiata la zona o la griglia della cella. Null senza edifici vicini:
# il percorso normale va già bene.
func _get_herd_zone_grid() -> AStarGrid2D:
	# Sponda del ruscello (2026-11-15, PathfindingService.HERD_STREAM_BANK_*): la griglia serve anche senza edifici.
	if _building_zone.is_empty() and not PathfindingService.herd_prefers_streams(macro_coords):
		return null
	var version := PathfindingService.get_grid_version(macro_coords)
	if _herd_zone_grid == null or _herd_zone_grid_version != version or _herd_zone_grid_revision != _building_zone_revision:
		_herd_zone_grid = PathfindingService.build_zone_grid(macro_coords, _building_zone)
		_herd_zone_grid_version = version
		_herd_zone_grid_revision = _building_zone_revision
	return _herd_zone_grid


# Il punto libero più vicino fuori dalla zona (`point` stesso se lo è già); nessuno trovato = `point`.
func _out_of_building_zone(point: Vector2) -> Vector2:
	if not _is_in_building_zone(Vector2i(point.floor())):
		return point
	var distance := ZONE_EXIT_SEARCH_STEP
	while distance < World.WIDTH:
		for angle_index in range(ZONE_EXIT_SEARCH_ANGLES):
			var candidate := _clamp_to_cell(point + Vector2.from_angle(TAU * angle_index / ZONE_EXIT_SEARCH_ANGLES) * distance)
			if not _is_wander_blocked(Vector2i(candidate.floor())):
				return candidate
		distance += ZONE_EXIT_SEARCH_STEP
	return point


# Centro della zona d'arrivo di una mandria: a un tratto dal bordo, come zona fuori dalla distanza dei centri dei gruppetti.
# I tentativi vanno via via più in dentro e più di lato; se falliscono tutti, il più lontano dagli edifici tra quelli provati.
func _walk_in_area_center(border_point: Vector2) -> Vector2:
	var inward := (Vector2(World.WIDTH, World.HEIGHT) * 0.5 - border_point).normalized()
	var best_point := _clamp_to_cell(border_point + inward * randf_range(WALK_IN_DEPTH_MIN, WALK_IN_DEPTH_MAX))
	if _cluster_avoid_buildings.is_empty():
		return best_point
	var avoid_distance := _cluster_building_avoid_distance()
	var best_distance := _nearest_building_distance(best_point, _cluster_avoid_buildings)
	var attempts := 1
	while best_distance <= avoid_distance and attempts < CLUSTER_SPAWN_MAX_ATTEMPTS:
		var progress := float(attempts) / float(CLUSTER_SPAWN_MAX_ATTEMPTS)
		var depth := randf_range(WALK_IN_DEPTH_MIN, lerpf(WALK_IN_DEPTH_MAX, WALK_IN_DEPTH_FALLBACK, progress))
		var point := _clamp_to_cell(border_point + inward.rotated(randf_range(-PI, PI) * 0.5 * progress) * depth)
		var distance := _nearest_building_distance(point, _cluster_avoid_buildings)
		if distance > best_distance:
			best_point = point
			best_distance = distance
		attempts += 1
	return best_point


func _is_in_building_zone(microcell: Vector2i) -> bool:
	if _building_zone.is_empty() or microcell.x < 0 or microcell.y < 0 or microcell.x >= World.WIDTH or microcell.y >= World.HEIGHT:
		return false
	return _building_zone[microcell.y * World.WIDTH + microcell.x] == 1


# Collisione di chi gironzola: gli ostacoli di sempre più la zona degli edifici.
func _is_wander_blocked(microcell: Vector2i) -> bool:
	return _is_in_building_zone(microcell) or (blocked_test.is_valid() and bool(blocked_test.call(microcell)))


# Chi si trova dentro la zona (edificio appena finito, fine di una fuga, arrivo a piedi) ne esce subito, di corsa.
# Con un percorso (2026-12-13, richiesta utente — conigli inchiodati tra vallo e conigliera): prima andava dritto in
# direzione opposta agli edifici entro il raggio, e dove le spinte si annullavano o un ostacolo era in mezzo restava
# fermo o faceva la spola per sempre. Ora va al punto fuori dalla zona più vicino che può raggiungere (stessa regione),
# lungo il percorso degli animali; se non avanza per GO_TO_BLOCKED_HOPS balzi ripianifica; se non c'è nessuna uscita
# raggiungibile gironzola dentro la zona per WANDER_ROAM_DAYS, poi riprova.
func _walk_out_of_building_zone(group: AnimalVisualGroup, delta: float) -> void:
	if not group.zone_exit_planned or group.zone_exit_revision != _building_zone_revision:
		if not _plan_zone_exit(group):
			group.wander_roam_timer = WANDER_ROAM_DAYS
			if DebugLogging.ENABLED and DebugLogging.SHOW_ANIMAL_GO_TO_LOGS:
				print("[ANIMAL ZONE] corpo %d in %s: nessuna uscita raggiungibile dalla zona degli edifici, gironzola." % [
					group.id, Vector2i(group.position.floor())])
			return
	while not group.zone_exit_path.is_empty() \
			and group.position.distance_to(group.zone_exit_path[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		group.zone_exit_path.pop_front()
	var goal: Vector2 = group.zone_exit_path[0] if not group.zone_exit_path.is_empty() else group.zone_exit_target
	var to_goal := goal - group.position
	var distance := to_goal.length()
	if distance > 0.000001:
		group.direction = to_goal / distance
	# Prede grosse al passo (2026-11-11): uscire dalla zona degli edifici non è un pericolo. Le piccole corrono come prima.
	var speed_fraction := walk_speed_fraction if _is_big_prey else 1.0
	var step := minf(hop_speed * speed_fraction * _wounded_speed_factor(group) * delta, distance)
	if step <= 0.0:
		group.zone_exit_planned = false
		return
	_move_with_collision(group, group.direction * step)
	if distance - goal.distance_to(group.position) >= step * GO_TO_BLOCKED_PROGRESS_RATIO:
		group.zone_exit_stuck_time = 0.0
		return
	group.zone_exit_stuck_time += delta
	if group.zone_exit_stuck_time >= hop_duration_max * GO_TO_BLOCKED_HOPS:
		group.zone_exit_stuck_time = 0.0
		group.zone_exit_planned = false


# Pianifica l'uscita dalla zona: true se ha trovato un punto fuori dalla zona raggiungibile e il percorso per andarci.
func _plan_zone_exit(group: AnimalVisualGroup) -> bool:
	group.zone_exit_planned = true
	group.zone_exit_revision = _building_zone_revision
	group.zone_exit_stuck_time = 0.0
	group.zone_exit_path.clear()
	var exit := _reachable_zone_exit(group.position)
	if exit.x < 0.0:
		return false
	var plan := PathfindingService.plan_waypoints(macro_coords, group.position, exit)
	group.zone_exit_target = plan["target"]
	group.zone_exit_path.assign(plan["path"])
	# Da un punto qualunque della microcella la linea verso il primo punto può tagliare un ostacolo: prima il centro.
	group.zone_exit_path.push_front(group.position.floor() + Vector2(0.5, 0.5))
	return true


# Come _out_of_building_zone, ma solo punti liberi nella stessa regione di `point` (raggiungibili a piedi); (-1, -1) se
# non ce n'è nessuno. Senza griglia della cella vale ogni punto libero, come prima.
func _reachable_zone_exit(point: Vector2) -> Vector2:
	var cell := PathfindingService.get_live_cell(macro_coords)
	var from := Vector2i(point.floor())
	var distance := ZONE_EXIT_SEARCH_STEP
	while distance < World.WIDTH:
		for angle_index in range(ZONE_EXIT_SEARCH_ANGLES):
			var candidate := _clamp_to_cell(point + Vector2.from_angle(TAU * angle_index / ZONE_EXIT_SEARCH_ANGLES) * distance)
			var microcell := Vector2i(candidate.floor())
			if _is_wander_blocked(microcell):
				continue
			if cell != null and not PathfindingService.is_reachable(cell, from, microcell):
				continue
			return Vector2(microcell) + Vector2(0.5, 0.5)
		distance += ZONE_EXIT_SEARCH_STEP
	return Vector2(-1.0, -1.0)


# Raggio della zona da evitare per i centri dei gruppetti, in microcelle (0 = nessuna zona).
func _cluster_building_avoid_distance() -> float:
	return building_avoidance_radius * CLUSTER_BUILDING_AVOID_MULTIPLIER


# Distanza dal centro dell'edificio (tra `buildings`) più vicino a `point`; INF se non ce ne sono.
func _nearest_building_distance(point: Vector2, buildings: Array) -> float:
	var nearest := INF
	for building_position in buildings:
		nearest = minf(nearest, point.distance_to(building_position))
	return nearest


# Posizione di un nuovo centro: punto casuale nella macrocella fuori dalla zona da evitare, fino a
# CLUSTER_SPAWN_MAX_ATTEMPTS tentativi; se falliscono tutti, il più lontano dagli edifici tra quelli provati. Gli
# edifici sono letti al momento da disturbance_source (un centro può nascere prima del primo controllo periodico).
func _random_cluster_position() -> Vector2:
	var avoid_distance := _cluster_building_avoid_distance()
	var buildings: Array = []
	if avoid_distance > 0.0 and disturbance_source.is_valid():
		buildings = (disturbance_source.call() as Dictionary).get("cluster_buildings", [])
	var best_point := Vector2(randf_range(0.0, World.WIDTH), randf_range(0.0, World.HEIGHT))
	if buildings.is_empty():
		return best_point
	var best_distance := _nearest_building_distance(best_point, buildings)
	var attempts := 1
	while best_distance <= avoid_distance and attempts < CLUSTER_SPAWN_MAX_ATTEMPTS:
		var point := Vector2(randf_range(0.0, World.WIDTH), randf_range(0.0, World.HEIGHT))
		var distance := _nearest_building_distance(point, buildings)
		if distance > best_distance:
			best_point = point
			best_distance = distance
		attempts += 1
	return best_point


# Centro dentro la zona da evitare: spinto a velocità costante (CLUSTER_BUILDING_PUSH_SPEED) in direzione opposta
# all'edificio più vicino, con la direzione di vagare girata nello stesso verso, finché non ne esce. I limiti della
# macrocella li applica _bounce_at_bounds subito dopo.
func _push_cluster_out_of_buildings(cluster: AnimalVisualGroup, delta: float) -> void:
	var avoid_distance := _cluster_building_avoid_distance()
	if avoid_distance <= 0.0 or _cluster_avoid_buildings.is_empty():
		return
	var nearest_distance := INF
	var nearest: Vector2 = Vector2.ZERO
	for building_position in _cluster_avoid_buildings:
		var distance: float = cluster.position.distance_to(building_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = building_position
	if nearest_distance > avoid_distance:
		return
	var offset: Vector2 = cluster.position - nearest
	var away: Vector2 = offset / nearest_distance if nearest_distance > 0.001 else Vector2.RIGHT.rotated(randf_range(0.0, TAU))
	cluster.direction = away
	cluster.position += away * minf(CLUSTER_BUILDING_PUSH_SPEED * delta, avoid_distance - nearest_distance + 0.01)


# Centro dentro un'area da evitare (avoid_rects): spinto fuori dal lato più vicino a CLUSTER_BUILDING_PUSH_SPEED, con la
# direzione di vagare girata nello stesso verso.
func _push_cluster_out_of_rects(cluster: AnimalVisualGroup, delta: float) -> void:
	for rect in avoid_rects:
		if not rect.has_point(cluster.position):
			continue
		var to_left := cluster.position.x - rect.position.x
		var to_right := rect.end.x - cluster.position.x
		var to_top := cluster.position.y - rect.position.y
		var to_bottom := rect.end.y - cluster.position.y
		var nearest := minf(minf(to_left, to_right), minf(to_top, to_bottom))
		var away := Vector2.LEFT
		if nearest == to_right:
			away = Vector2.RIGHT
		elif nearest == to_top:
			away = Vector2.UP
		elif nearest == to_bottom:
			away = Vector2.DOWN
		cluster.direction = away
		cluster.position += away * minf(CLUSTER_BUILDING_PUSH_SPEED * delta, nearest + 0.5)
		return


# true se almeno un animale disegnato sta dentro `rect` (in microcelle): passaggi delle trappole a mandria (SnareService).
func has_individual_in_rect(rect: Rect2) -> bool:
	for group in _groups:
		if rect.has_point((group as AnimalVisualGroup).position):
			return true
	return false


# Posizioni dei centri dei gruppetti (in microcelle), per la misura temporanea dei lacci (SnareService).
func get_cluster_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for cluster in _clusters:
		positions.append((cluster as AnimalVisualGroup).position)
	return positions


# Direzione e intensità del disagio di UN individuo. Umani: solo il più vicino, e solo se entro
# discomfort_radius (oltre, escluso subito senza altri calcoli). Edifici: ciascuno entro
# building_avoidance_radius contribuisce. Intensità di ogni contributo = 1 - distanza/raggio (più vicino,
# più forte); somma normalizzata come direzione, lunghezza (massimo 1) come intensità.
func _evaluate_avoidance(group: AnimalVisualGroup, humans: Array, buildings: Array, no_sources: bool) -> void:
	group.avoid_direction = Vector2.ZERO
	group.avoid_weight = 0.0
	if no_sources:
		return
	var push := Vector2.ZERO
	if not humans.is_empty():
		var nearest_distance_sq := INF
		var nearest: Vector2 = Vector2.ZERO
		for human_position in humans:
			var distance_sq: float = group.position.distance_squared_to(human_position)
			if distance_sq < nearest_distance_sq:
				nearest_distance_sq = distance_sq
				nearest = human_position
		if nearest_distance_sq <= discomfort_radius * discomfort_radius:
			push += _away_from(group.position, nearest, discomfort_radius)
	var building_radius_sq := building_avoidance_radius * building_avoidance_radius
	for building_position in buildings:
		if group.position.distance_squared_to(building_position) <= building_radius_sq:
			push += _away_from(group.position, building_position, building_avoidance_radius)
	var push_length := push.length()
	if push_length <= 0.0001:
		return
	group.avoid_direction = push / push_length
	group.avoid_weight = minf(push_length, 1.0)


# Vettore di allontanamento da `source` pesato per vicinanza (1 a contatto, 0 al bordo di `radius`).
# Sovrapposti (distanza ~0): direzione casuale, così l'animale si sposta comunque.
func _away_from(from_position: Vector2, source: Vector2, radius: float) -> Vector2:
	var offset := from_position - source
	var distance := offset.length()
	var away: Vector2 = offset / distance if distance > 0.001 else Vector2.RIGHT.rotated(randf_range(0.0, TAU))
	# Curva con la distanza (AVOID_CURVE_EXPONENT, in cima al file): ~0 al bordo del raggio, 1 a contatto.
	return away * pow(1.0 - clampf(distance / radius, 0.0, 1.0), AVOID_CURVE_EXPONENT)


# Fuga su evento (2026-09-26, comportamento step 2 — chiamata da ThrowAction a ogni lancio partito, a segno o a
# vuoto): in TUTTI i renderer vivi, ogni individuo entro il flee_radius della propria specie da
# `event_point` fugge per FLEE_DURATION_DAYS, allontanandosi da `threat_point` (il cacciatore). Punti in
# coordinate locali delle rispettive macrocelle (`event_macro`/`threat_macro`), convertiti per ogni
# renderer, così la fuga attraversa anche il confine tra celle vive.
static func trigger_flee(event_macro: Vector2i, event_point: Vector2, threat_macro: Vector2i, threat_point: Vector2) -> void:
	for renderer in _live_renderers:
		if is_instance_valid(renderer):
			renderer._start_flee(event_macro, event_point, threat_macro, threat_point)


func _start_flee(event_macro: Vector2i, event_point: Vector2, threat_macro: Vector2i, threat_point: Vector2) -> void:
	if flee_radius <= 0.0 or _groups.is_empty():
		return
	var event_local: Vector2 = event_point + Vector2(event_macro - macro_coords) * World.WIDTH
	var threat_local: Vector2 = threat_point + Vector2(threat_macro - macro_coords) * World.WIDTH
	var flee_radius_sq := flee_radius * flee_radius
	for group in _groups:
		if group.position.distance_squared_to(event_local) > flee_radius_sq:
			continue
		var away: Vector2 = group.position - threat_local
		if away.length_squared() < 0.000001:
			away = group.position - event_local
		if away.length_squared() < 0.000001:
			away = Vector2.RIGHT.rotated(randf_range(0.0, TAU))
		group.flee_direction = away.normalized()
		group.direction = group.flee_direction
		group.flee_timer = FLEE_DURATION_DAYS


# --- Temporizzazione di _process (2026-09-26, DebugLogging.SHOW_ANIMAL_PROCESS_TIMING) ---
# Somma, su tutti i renderer, del tempo speso in _process e nel solo controllo del disagio; ogni
# TIMING_PRINT_INTERVAL_MSEC stampa la media per frame. Solo diagnostica, spenta di default.
const TIMING_PRINT_INTERVAL_MSEC: int = 5000
static var _timing_process_usec: int = 0
static var _timing_check_usec: int = 0
static var _timing_start_frame: int = -1
static var _timing_last_print_msec: int = 0


static func _is_timing_enabled() -> bool:
	return DebugLogging.ENABLED and DebugLogging.SHOW_ANIMAL_PROCESS_TIMING


func _record_process_timing(usec: int) -> void:
	_timing_process_usec += usec
	var now_msec := Time.get_ticks_msec()
	if _timing_start_frame < 0:
		_timing_start_frame = Engine.get_process_frames()
		_timing_last_print_msec = now_msec
		return
	if now_msec - _timing_last_print_msec < TIMING_PRINT_INTERVAL_MSEC:
		return
	var frames: int = maxi(Engine.get_process_frames() - _timing_start_frame, 1)
	var individual_count := 0
	for renderer in _live_renderers:
		if is_instance_valid(renderer):
			individual_count += renderer._groups.size()
	print("[ANIMAL TIMING] _process di tutti i renderer: %.3f ms/frame medi (di cui controllo disagio %.3f ms/frame), %d renderer, %d individui, %d frame." % [
		float(_timing_process_usec) / 1000.0 / frames, float(_timing_check_usec) / 1000.0 / frames,
		_live_renderers.size(), individual_count, frames
	])
	_timing_process_usec = 0
	_timing_check_usec = 0
	_timing_start_frame = Engine.get_process_frames()
	_timing_last_print_msec = now_msec


# --- Comportamenti (2026-10-31, motore unico degli animali passo 7a) ---
# Chi regge il copione di un animale (oggi nessuno: la fauna resta WANDER) gli assegna un comportamento per id. Un
# nuovo comportamento riparte da capo (percorso, fasi, arrivo); tornando a WANDER le fasi ripartono a caso come alla
# nascita. `point` = meta (GO_TO), centro (STAND_AROUND) o bersaglio (CHASE). false se l'id non è di questo renderer.
func set_individual_behavior(individual_id: int, behavior: AnimalVisualGroup.Behavior, point: Vector2 = Vector2.ZERO,
		ring_min: float = 0.0, ring_max: float = 0.0, speed_scale: float = 1.0, run: bool = false) -> bool:
	var group := get_individual_by_id(individual_id)
	if group == null:
		return false
	group.behavior = behavior
	group.behavior_point = point
	group.behavior_ring_min = ring_min
	group.behavior_ring_max = maxf(ring_max, ring_min)
	group.behavior_look_point = point
	group.behavior_speed_scale = speed_scale
	group.behavior_run = run
	group.behavior_arrived = false
	group.behavior_path.clear()
	group.behavior_path_planned = false
	group.behavior_blocked_time = 0.0
	group.behavior_replan_via_center = false
	if behavior == AnimalVisualGroup.Behavior.WANDER:
		_randomize_group_phase(group)
	elif behavior == AnimalVisualGroup.Behavior.STAND_AROUND:
		_start_stand_walk(group)
	else:
		_start_hop_cycle(group)
	return true


# Come set_individual_behavior, per id, senza conoscere il renderer (il copione di una visita, WildAnimalVisitService).
static func set_live_behavior(individual_id: int, behavior: AnimalVisualGroup.Behavior, point: Vector2 = Vector2.ZERO,
		ring_min: float = 0.0, ring_max: float = 0.0, speed_scale: float = 1.0, run: bool = false) -> void:
	var renderer = _live_individual_renderers.get(individual_id, null)
	if renderer != null and is_instance_valid(renderer):
		renderer.set_individual_behavior(individual_id, behavior, point, ring_min, ring_max, speed_scale, run)


# --- Mandria che cambia cella (2026-11-01, passo 7c): la decide GameScene._refresh_animal_individuals ---

# Gli individui da `first_index` in poi (appena nati, in coda a _groups) partono dal bordo e camminano fin dove stavano
# per nascere. Se è entrata tutta la mandria (first_index 0) la sua zona si sposta prima a un tratto dal bordo.
func start_herd_walk_in(first_index: int, border_point: Vector2) -> void:
	_refresh_building_zone()
	var cluster_shifts: Dictionary = {}
	if first_index == 0:
		var area_center := _walk_in_area_center(border_point)
		for c in range(_clusters.size()):
			var moved := area_center + Vector2.from_angle(randf() * TAU) * randf() * WALK_IN_AREA_RADIUS
			cluster_shifts[c] = moved - _clusters[c].position
			_clusters[c].position = moved
	for i in range(first_index, _groups.size()):
		var body: AnimalVisualGroup = _groups[i]
		var shift: Vector2 = cluster_shifts.get(body.cluster_index, Vector2.ZERO)
		var target := _out_of_building_zone(_clamp_to_cell(body.position + shift))
		body.position = _herd_border_spot(border_point)
		set_individual_behavior(body.id, AnimalVisualGroup.Behavior.GO_TO, target, 0.0, 0.0, walk_speed_fraction)
		_begin_herd_walk(body, AnimalVisualGroup.HerdWalk.ENTERING, WALK_IN_MAX_DAYS)
	_refresh_instances()


# DEBUG (2026-11-10, pulsante 🦌+ della DebugBar): sposta tutta la mandria vicino a `point` (il centro del villaggio),
# fuori dalla distanza che i gruppetti tengono dagli edifici e in un punto che la nebbia lascia vedere (visibility_test),
# il più vicino possibile, preferendo quelli lontani dagli umani (sennò scappa subito). Poi vaga come sempre.
func debug_move_herd_near(point: Vector2) -> void:
	_refresh_building_zone()
	var humans: Array = []
	if disturbance_source.is_valid():
		humans = (disturbance_source.call() as Dictionary).get("humans", [])
	var start := _cluster_building_avoid_distance() + 1.0
	var spot := Vector2(-1, -1)
	var fallback := Vector2(-1, -1)
	var distance := start
	while distance < World.WIDTH and spot.x < 0.0:
		for angle_index in range(24):
			var candidate := _clamp_to_cell(point + Vector2.from_angle(TAU * angle_index / 24.0) * distance)
			var microcell := Vector2i(candidate.floor())
			if _is_wander_blocked(microcell) or (visibility_test.is_valid() and not bool(visibility_test.call(microcell))):
				continue
			if fallback.x < 0.0:
				fallback = candidate
			if _nearest_point_distance(candidate, humans) > discomfort_radius + 2.0:
				spot = candidate
				break
		distance += 1.0
	if spot.x < 0.0:
		spot = fallback if fallback.x >= 0.0 else _out_of_building_zone(_clamp_to_cell(point + Vector2.RIGHT * start))
	var cluster_shifts: Dictionary = {}
	for c in range(_clusters.size()):
		var moved := _clamp_to_cell(spot + Vector2.from_angle(randf() * TAU) * randf() * 2.0)
		cluster_shifts[c] = moved - _clusters[c].position
		_clusters[c].position = moved
	for body in _groups:
		var target := _clamp_to_cell(spot + Vector2.from_angle(randf() * TAU) * randf() * 3.0)
		body.position = target if not _is_wander_blocked(Vector2i(target.floor())) else spot
	_refresh_instances()
	print("[WILD FAUNA] DEBUG: mandrietta spostata in %s (centro villaggio %s, %d animali)" % [str(spot.snapped(Vector2(0.1, 0.1))),
		str(point), _groups.size()])


static func _nearest_point_distance(point: Vector2, others: Array) -> float:
	var best := INF
	for other in others:
		best = minf(best, point.distance_to(other))
	return best


# Lato d'uscita della mandria (WildFaunaService.herd_exit_side, da GameScene a ogni riconciliazione); uno nuovo riarma
# l'avviso d'arrivo al bordo.
func set_herd_exit_side(side: Vector2i) -> void:
	if side == herd_exit_side:
		return
	herd_exit_side = side
	_herd_exit_reported = false


# Centri dei gruppetti in media entro HERD_EXIT_MARGIN dal bordo d'uscita: una volta sola per lato, poi decide GameScene.
func _check_herd_exit() -> void:
	if herd_exit_side == Vector2i.ZERO or _herd_exit_reported or _herd_leaving or _clusters.is_empty():
		return
	var mean := Vector2.ZERO
	for cluster in _clusters:
		mean += cluster.position
	mean /= float(_clusters.size())
	var reached := false
	match herd_exit_side:
		Vector2i(1, 0):
			reached = mean.x >= World.WIDTH - HERD_EXIT_MARGIN
		Vector2i(-1, 0):
			reached = mean.x <= HERD_EXIT_MARGIN
		Vector2i(0, 1):
			reached = mean.y >= World.HEIGHT - HERD_EXIT_MARGIN
		Vector2i(0, -1):
			reached = mean.y <= HERD_EXIT_MARGIN
	if reached:
		_herd_exit_reported = true
		herd_exit_reached.emit()


# Mandria già nella cella quando questa si accende, arrivata da una cella accanto (chi la segue): tutta vicino al bordo
# da cui è entrata, come a fine ingresso a piedi, invece che sparsa a caso.
func place_herd_near_border(border_point: Vector2) -> void:
	_refresh_building_zone()
	var area_center := _walk_in_area_center(border_point)
	var cluster_shifts: Dictionary = {}
	for c in range(_clusters.size()):
		var moved := _clamp_to_cell(area_center + Vector2.from_angle(randf() * TAU) * randf() * WALK_IN_AREA_RADIUS)
		cluster_shifts[c] = moved - _clusters[c].position
		_clusters[c].position = moved
	for body in _groups:
		var target := _out_of_building_zone(_clamp_to_cell(body.position + cluster_shifts.get(body.cluster_index, Vector2.ZERO)))
		body.position = target if not _is_wander_blocked(Vector2i(target.floor())) else area_center
	_refresh_instances()


# Tutti verso il punto del bordo, dove spariscono uno a uno. Il renderer vuoto lo toglie la riconciliazione successiva.
func start_herd_leaving(border_point: Vector2) -> void:
	_refresh_building_zone()
	_herd_leaving = true
	for body in _groups:
		set_individual_behavior(body.id, AnimalVisualGroup.Behavior.GO_TO, _herd_border_spot(border_point), 0.0, 0.0,
			walk_speed_fraction)
		_begin_herd_walk(body, AnimalVisualGroup.HerdWalk.LEAVING, WALK_OUT_MAX_DAYS)


func is_herd_leaving() -> bool:
	return _herd_leaving


# La mandria è tornata mentre usciva: chi è ancora dentro si gira e resta.
func cancel_herd_leaving() -> void:
	_herd_leaving = false
	for body in _groups:
		if body.herd_walk == AnimalVisualGroup.HerdWalk.LEAVING:
			body.herd_walk = AnimalVisualGroup.HerdWalk.NONE
			set_individual_behavior(body.id, AnimalVisualGroup.Behavior.WANDER)
	_release_herd_zone_grid_if_idle()


# La griglia dei percorsi occupa memoria: si tiene solo finché c'è chi cammina.
func _release_herd_zone_grid_if_idle() -> void:
	if _herd_zone_grid == null:
		return
	for body in _groups:
		if body.herd_walk != AnimalVisualGroup.HerdWalk.NONE:
			return
	_herd_zone_grid = null


func _begin_herd_walk(body: AnimalVisualGroup, walk: AnimalVisualGroup.HerdWalk, max_days: float) -> void:
	body.herd_walk = walk
	body.herd_walk_delay = randf() * WALK_STAGGER_DAYS
	body.herd_walk_timer = max_days


func _finish_herd_walk(body: AnimalVisualGroup) -> void:
	if body.herd_walk == AnimalVisualGroup.HerdWalk.LEAVING:
		_herd_exited_ids[body.id] = true
		return
	body.herd_walk = AnimalVisualGroup.HerdWalk.NONE
	set_individual_behavior(body.id, AnimalVisualGroup.Behavior.WANDER)
	_release_herd_zone_grid_if_idle()


func _clamp_to_cell(point: Vector2) -> Vector2:
	return point.clamp(Vector2(0.5, 0.5), Vector2(World.WIDTH - 0.5, World.HEIGHT - 0.5))


# Un punto attorno a quello scelto sul bordo, se libero; altrimenti quello.
func _herd_border_spot(border_point: Vector2) -> Vector2:
	var spot := _clamp_to_cell(border_point + Vector2(randf_range(-WALK_BORDER_SPREAD, WALK_BORDER_SPREAD),
		randf_range(-WALK_BORDER_SPREAD, WALK_BORDER_SPREAD)))
	if blocked_test.is_valid() and bool(blocked_test.call(Vector2i(spot.floor()))):
		return border_point
	return spot


# Toglie un individuo per id, senza conoscere il renderer (chi è uscito dal bordo in una visita).
# Salute massima di un individuo vivo di qualunque renderer, 0 se non c'è.
static func get_live_max_health(individual_id: int) -> float:
	var individual: AnimalVisualGroup = _live_individuals.get(individual_id, null)
	var renderer = _live_individual_renderers.get(individual_id, null)
	if individual == null or renderer == null or not is_instance_valid(renderer):
		return 0.0
	return renderer._max_health_for(individual.age_band)


static func remove_live_individual(individual_id: int) -> void:
	var renderer = _live_individual_renderers.get(individual_id, null)
	if renderer != null and is_instance_valid(renderer):
		renderer.remove_individual(individual_id)


# Corpo con identità (2026-11-01, passo 7b.1): un animale seguito per individuo (il branco) in questo renderer, nel punto
# dato, senza gruppetto. Lo governa chi regge il suo copione: non conta per le quote di set_population_by_age, quindi va
# in un renderer che non ne riceve (GameScene._sync_wild_animal_visit_bodies).
func add_identified_individual(age_band: GameTypes.AgeBand, at_position: Vector2, group_id: int, animal_id: int) -> AnimalVisualGroup:
	var individual := _make_random_group(age_band)
	individual.id = _next_individual_id
	_next_individual_id += 1
	individual.species_name = species_name
	individual.cluster_index = -1
	individual.position = at_position
	individual.health = _max_health_for(age_band)
	individual.macro_coords = macro_coords
	individual.wild_group_id = group_id
	individual.wild_animal_id = animal_id
	_live_individuals[individual.id] = individual
	_live_individual_renderers[individual.id] = self
	_groups.append(individual)
	_refresh_instances()
	return individual


# Sposta il punto del comportamento in corso senza farlo ripartire: il bersaglio di CHASE che si muove, o una nuova
# meta di GO_TO (il percorso si ripianifica da sé al cambio di meta).
func set_individual_behavior_point(individual_id: int, point: Vector2) -> void:
	var group := get_individual_by_id(individual_id)
	if group != null:
		group.behavior_point = point


# GO_TO arrivato alla meta, CHASE a contatto col bersaglio. false se l'id non è di questo renderer.
func has_individual_arrived(individual_id: int) -> bool:
	var group := get_individual_by_id(individual_id)
	return group != null and group.behavior_arrived


func _step_behavior(group: AnimalVisualGroup, delta: float) -> void:
	match group.behavior:
		AnimalVisualGroup.Behavior.GO_TO:
			_step_go_to(group, delta)
		AnimalVisualGroup.Behavior.STAND_AROUND:
			_step_stand_around(group, delta)
		AnimalVisualGroup.Behavior.CHASE:
			_step_chase(group, delta)


# Solo l'alternanza balzo/pausa (hop_duration_*/hop_pause_*), sempre in movimento: GO_TO e CHASE non si riposano.
func _start_hop_cycle(group: AnimalVisualGroup) -> void:
	group.macro_phase = AnimalVisualGroup.MacroPhase.MOVING
	group.micro_phase = AnimalVisualGroup.MicroPhase.HOPPING
	group.micro_phase_timer = randf_range(hop_duration_min, hop_duration_max)


# Avanza balzo/pausa di un frame; true se in questo frame comincia un balzo.
func _advance_hop_cycle(group: AnimalVisualGroup, delta: float) -> bool:
	group.micro_phase_timer -= delta
	if group.micro_phase_timer > 0.0:
		return false
	if group.micro_phase == AnimalVisualGroup.MicroPhase.HOPPING:
		group.micro_phase = AnimalVisualGroup.MicroPhase.HOP_PAUSE
		group.micro_phase_timer = randf_range(hop_pause_min, hop_pause_max)
		return false
	group.micro_phase = AnimalVisualGroup.MicroPhase.HOPPING
	group.micro_phase_timer = randf_range(hop_duration_min, hop_duration_max)
	return true


# Un balzo lungo `direction`, al massimo per `distance`: hop_speed della specie (rallentato se ferito) con la
# collisione di sempre. Nella pausa non si muove.
func _hop_toward(group: AnimalVisualGroup, distance: float, delta: float) -> void:
	if group.micro_phase != AnimalVisualGroup.MicroPhase.HOPPING or distance <= 0.0:
		return
	var speed := hop_speed * group.behavior_speed_scale * _wounded_speed_factor(group)
	_move_with_collision(group, group.direction * minf(speed * delta, distance))


# GO_TO: segue il percorso A* (PathfindingService.plan_waypoints, ripianificato se cambiano meta o blocchi della
# cella), a balzi; arrivato entro GO_TO_REACH_DISTANCE dalla meta si ferma con behavior_arrived.
func _step_go_to(group: AnimalVisualGroup, delta: float) -> void:
	if group.herd_walk != AnimalVisualGroup.HerdWalk.NONE:
		group.herd_walk_timer -= delta
		if group.herd_walk_timer <= 0.0:
			_finish_herd_walk(group)
			return
		if group.herd_walk_delay > 0.0:
			group.herd_walk_delay -= delta
			return
	if group.behavior_arrived:
		return
	var block_version := PathfindingService.get_block_version(macro_coords)
	if not group.behavior_path_planned or group.behavior_path_target != group.behavior_point \
			or group.behavior_path_block_version != block_version:
		var zone_grid: AStarGrid2D = _get_herd_zone_grid() if group.herd_walk != AnimalVisualGroup.HerdWalk.NONE else null
		var plan := PathfindingService.plan_waypoints(macro_coords, group.position, group.behavior_point, zone_grid)
		group.behavior_point = plan["target"]
		group.behavior_path.assign(plan["path"])
		# Dopo un blocco: prima al centro della sua microcella, da dove i tratti del percorso sono controllati.
		if group.behavior_replan_via_center:
			group.behavior_replan_via_center = false
			group.behavior_path.push_front(group.position.floor() + Vector2(0.5, 0.5))
		group.behavior_path_planned = true
		group.behavior_path_target = group.behavior_point
		group.behavior_path_block_version = block_version
	while not group.behavior_path.is_empty() \
			and group.position.distance_to(group.behavior_path[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		group.behavior_path.pop_front()
	var goal: Vector2 = group.behavior_path[0] if not group.behavior_path.is_empty() else group.behavior_point
	var to_goal := goal - group.position
	var distance := to_goal.length()
	if group.behavior_path.is_empty() and distance <= GO_TO_REACH_DISTANCE:
		group.behavior_arrived = true
		if group.herd_walk != AnimalVisualGroup.HerdWalk.NONE:
			_finish_herd_walk(group)
		return
	if distance > 0.000001:
		group.direction = to_goal / distance
	if not group.behavior_run:
		_advance_hop_cycle(group, delta)
	var hopping := group.micro_phase == AnimalVisualGroup.MicroPhase.HOPPING and distance > 0.0
	_hop_toward(group, distance, delta)
	if hopping:
		_check_go_to_progress(group, goal, distance, delta)


# GO_TO che non avanza (2026-11-07, richiesta utente — lupo incastrato contro lo spigolo della Fossa: il percorso è
# controllato da centro a centro delle microcelle, ma l'animale parte da un punto qualunque della sua, e la linea dritta
# verso il punto successivo può tagliare l'angolo di una microcella bloccata; la collisione lo respingeva per sempre).
# Se durante i balzi si avvicina alla meta di meno di GO_TO_BLOCKED_PROGRESS_RATIO di quanto dovrebbe per
# GO_TO_BLOCKED_HOPS balzi interi, il percorso si ricalcola dalla posizione vera passando dal centro della microcella.
const GO_TO_BLOCKED_PROGRESS_RATIO: float = 0.25
const GO_TO_BLOCKED_HOPS: float = 3.0


func _check_go_to_progress(group: AnimalVisualGroup, goal: Vector2, distance_before: float, delta: float) -> void:
	var intended := minf(hop_speed * group.behavior_speed_scale * _wounded_speed_factor(group) * delta, distance_before)
	if intended <= 0.0:
		return
	if distance_before - goal.distance_to(group.position) >= intended * GO_TO_BLOCKED_PROGRESS_RATIO:
		group.behavior_blocked_time = 0.0
		return
	group.behavior_blocked_time += delta
	if group.behavior_blocked_time < hop_duration_max * GO_TO_BLOCKED_HOPS:
		return
	group.behavior_blocked_time = 0.0
	group.behavior_path_planned = false
	group.behavior_replan_via_center = true
	if DebugLogging.ENABLED and DebugLogging.SHOW_ANIMAL_GO_TO_LOGS:
		print("[ANIMAL GO_TO] corpo %d fermo in %s verso %s: percorso ricalcolato passando dal centro della microcella." % [
			group.id, Vector2i(group.position.floor()), Vector2i(goal.floor())])


# CHASE: dritto verso il bersaglio (behavior_point, aggiornato dal copione), a balzi e pause, con la collisione; a
# contatto (CHASE_CONTACT_DISTANCE) resta fermo con behavior_arrived finché il bersaglio non si allontana.
func _step_chase(group: AnimalVisualGroup, delta: float) -> void:
	var to_target := group.behavior_point - group.position
	var distance := to_target.length()
	group.behavior_arrived = distance <= CHASE_CONTACT_DISTANCE
	if distance > 0.000001:
		group.direction = to_target / distance
	if group.behavior_arrived:
		return
	_advance_hop_cycle(group, delta)
	var from_position := group.position
	_hop_toward(group, distance - CHASE_CONTACT_DISTANCE, delta)
	if _in_chase_no_enter(group.position) and not _in_chase_no_enter(from_position):
		group.position = from_position


func _in_chase_no_enter(point: Vector2) -> bool:
	for i in range(mini(chase_no_enter_points.size(), chase_no_enter_radii.size())):
		if chase_no_enter_points[i].distance_to(point) <= chase_no_enter_radii[i]:
			return true
	return false


# STAND_AROUND: va a balzi verso un punto dell'anello attorno a behavior_point (direzione ripresa a ogni balzo, con un
# piccolo scarto e la spinta del disagio verso umani ed edifici come nel vagare); arrivato, o finita la fase di
# movimento (movement_phase_duration_*), si ferma rivolto al centro per una fase di riposo (rest_phase_duration_*),
# poi sceglie un altro punto.
func _step_stand_around(group: AnimalVisualGroup, delta: float) -> void:
	group.macro_phase_timer -= delta
	if group.macro_phase == AnimalVisualGroup.MacroPhase.RESTING:
		if group.macro_phase_timer <= 0.0:
			_start_stand_walk(group)
		return
	var to_point := group.behavior_stand_point - group.position
	var distance := to_point.length()
	if distance <= STAND_REACH_DISTANCE or group.macro_phase_timer <= 0.0:
		group.macro_phase = AnimalVisualGroup.MacroPhase.RESTING
		group.macro_phase_timer = randf_range(rest_phase_duration_min, rest_phase_duration_max)
		var to_look := group.behavior_look_point - group.position
		if to_look.length_squared() > 0.000001:
			group.direction = to_look.normalized()
		return
	if _advance_hop_cycle(group, delta):
		group.direction = Vector2.from_angle(to_point.angle() + randf_range(-1.0, 1.0) * STAND_HEADING_JITTER)
		_apply_avoidance_on_hop(group)
		_apply_building_reactions_on_hop(group)
	_hop_toward(group, distance, delta)


# All'inizio di un balzo la direzione si piega verso la spinta degli edifici, con la forza della specie, come il disagio.
func _apply_building_reactions_on_hop(group: AnimalVisualGroup) -> void:
	if reaction_points.is_empty():
		return
	var push := building_push(group.position, reaction_points, reaction_radii)
	if push.length_squared() > 0.000001:
		group.direction = Vector2.from_angle(lerp_angle(group.direction.angle(), push.angle(),
			clampf(push.length() * avoidance_strength, 0.0, 1.0)))


# Spinta degli edifici su un animale in `from_position` (microcelle): somma dei contributi entro il raggio di ciascuno.
# Raggio positivo = respinge, con la curva del disagio (AVOID_CURVE_EXPONENT: 0 al bordo, 1 a contatto); negativo = attira,
# ATTRACTION_WEIGHT costante, nullo entro ATTRACTION_STOP_DISTANCE (saltato con include_attraction false). Direzione =
# verso della somma, intensità = sua lunghezza (massimo 1).
static func building_push(from_position: Vector2, points: Array[Vector2], radii: Array[float],
		include_attraction: bool = true) -> Vector2:
	var push := Vector2.ZERO
	for i in range(points.size()):
		var offset := from_position - points[i]
		var distance := offset.length()
		var radius := absf(radii[i])
		if distance > radius:
			continue
		if radii[i] > 0.0:
			var away: Vector2 = offset / distance if distance > 0.001 else Vector2.RIGHT.rotated(randf() * TAU)
			push += away * pow(1.0 - distance / radius, AVOID_CURVE_EXPONENT)
		elif include_attraction and distance > ATTRACTION_STOP_DISTANCE:
			push -= offset / distance * ATTRACTION_WEIGHT
	return push.limit_length(1.0)


# Nuovo punto dell'anello su una microcella libera: tra STAND_POINT_ATTEMPTS tentativi il meno spinto dagli edifici che
# respingono (il fuoco); nessuno libero = resta dov'è. Poi fase di movimento; il primo balzo parte subito.
func _start_stand_walk(group: AnimalVisualGroup) -> void:
	group.behavior_stand_point = group.position
	var best_repulsion := INF
	for attempt in range(STAND_POINT_ATTEMPTS):
		var point := group.behavior_point + Vector2.RIGHT.rotated(randf() * TAU) \
			* randf_range(group.behavior_ring_min, group.behavior_ring_max)
		point = point.clamp(Vector2.ZERO, Vector2(float(World.WIDTH) - 0.001, float(World.HEIGHT) - 0.001))
		if blocked_test.is_valid() and bool(blocked_test.call(Vector2i(point.floor()))):
			continue
		var repulsion := building_push(point, reaction_points, reaction_radii, false).length()
		if repulsion < best_repulsion:
			group.behavior_stand_point = point
			best_repulsion = repulsion
			if repulsion <= 0.0:
				break
	group.macro_phase = AnimalVisualGroup.MacroPhase.MOVING
	group.macro_phase_timer = randf_range(movement_phase_duration_min, movement_phase_duration_max)
	group.micro_phase = AnimalVisualGroup.MicroPhase.HOP_PAUSE
	group.micro_phase_timer = 0.0


# Spostamento di un singolo individuo con collisione (2026-09-27, pathfinding step 4 — balzi e fuga, tutte le
# specie; i centri dei gruppetti non collidono). Se `displacement` porterebbe in una microcella BLOCCATA diversa da
# quella attuale, l'individuo SCORRE lungo l'ostacolo: prova lo spostamento solo sull'asse x, poi solo sull'asse y,
# e tiene il primo che finisce in una microcella libera (o resta in quella attuale); se sono bloccati entrambi
# (angolo) resta fermo per questo frame. La direzione non viene mai invertita dall'ostacolo (prima rimbalzava,
# rimandando gli animali verso l'insediamento e annullando il disagio). Chi è già su una microcella bloccata
# (seminato su una roccia, edificio costruito sopra) può uscirne liberamente: conta solo l'ingresso. Senza
# blocked_test, o fuori dalla macrocella: come prima. La regola è PathfindingService.move_with_collision (2026-10-28),
# condivisa con gli animali in visita. `respect_building_zone` (chi gironzola): la zona degli edifici blocca come un ostacolo.
func _move_with_collision(group: AnimalVisualGroup, displacement: Vector2, respect_building_zone: bool = false) -> void:
	var test: Callable = _is_wander_blocked if respect_building_zone and not _building_zone.is_empty() else blocked_test
	var next_position := PathfindingService.move_with_collision(test, group.position, displacement, macro_coords)
	if next_position == group.position:
		return
	# Scivolato su un solo asse contro un ostacolo (2026-11-28, richiesta utente — uro che saliva restando rivolto in
	# orizzontale): il corpo si gira verso lo spostamento vero, così cammina lungo l'ostacolo invece di traslare di lato.
	var moved := next_position - group.position
	if displacement.length_squared() > 0.0 and moved.normalized().dot(displacement.normalized()) < 0.999:
		group.direction = moved.normalized()
	group.position = next_position
	_bounce_at_bounds(group)


func _bounce_at_bounds(group: AnimalVisualGroup) -> void:
	if group.position.x < 0.0:
		group.position.x = 0.0
		group.direction.x = abs(group.direction.x)
	elif group.position.x > World.WIDTH:
		group.position.x = World.WIDTH
		group.direction.x = -abs(group.direction.x)

	if group.position.y < 0.0:
		group.position.y = 0.0
		group.direction.y = abs(group.direction.y)
	elif group.position.y > World.HEIGHT:
		group.position.y = World.HEIGHT
		group.direction.y = -abs(group.direction.y)


# La scala per age_band (size_multiplier_by_age) è applicata moltiplicando direttamente i
# vettori di base x/y del transform (assi locali del mesh), MAI tramite Transform2D.scaled() —
# quel metodo storicamente in Godot ha una semantica ambigua su cosa tocca esattamente
# (basis e/o origin a seconda della versione); moltiplicare x/y a mano è inequivocabile: scala
# solo gli assi locali, mai la posizione già scritta in origin.
func _write_instance_transform(index: int, group: AnimalVisualGroup) -> void:
	# Mappa 2D nascosta (vista 3D, 2026-11-22): il MultiMesh 2D non si vede, niente scrittura (~3,7 ms a fotogramma).
	# Il 3D legge le posizioni dagli individui, non da qui; tornando al 2D _notification riscrive tutto.
	if not is_visible_in_tree():
		return
	if not _is_visible_now(group.position):
		# Istanza nascosta: basi a zero (nessun triangolo visibile), origine alla posizione vera.
		_multimesh.set_instance_transform_2d(index, Transform2D(Vector2.ZERO, Vector2.ZERO, group.position * CELL_SIZE))
		return
	var transform := Transform2D(group.direction.angle(), group.position * CELL_SIZE)
	var scale: float = 1.0
	if group.age_band >= 0 and group.age_band < size_multiplier_by_age.size():
		scale = float(size_multiplier_by_age[group.age_band])
	transform.x *= scale
	transform.y *= scale
	_multimesh.set_instance_transform_2d(index, transform)


# Microcella dell'animale (posizione float 0..100, il bordo 100.0 ricade nell'ultima microcella)
# interrogata con visibility_test — vedi il campo.
func _is_visible_now(position: Vector2) -> bool:
	if not visibility_test.is_valid():
		return true
	var cell := Vector2i(
		clampi(int(floor(position.x)), 0, World.WIDTH - 1),
		clampi(int(floor(position.y)), 0, World.HEIGHT - 1)
	)
	return bool(visibility_test.call(cell))


# Corpo a goccia (ventaglio con raggio Y assottigliato verso il muso e allargato verso i
# fianchi) + due orecchie lunghe protese in avanti oltre il muso + coda (piccolo cerchio)
# accumulati in un'unica sessione SurfaceTool con un UNICO colore uniforme, cosicché ogni
# specie resti un solo MultiMesh/una sola draw call indipendentemente dal numero di gruppi.
# Asse locale +X = direzione di marcia (stessa convenzione di FISH in MicroCellRenderer).
# Chiamata dal nodo che istanzia AnimalGroupRenderer (oggi MacroCellScene), mai da questa
# classe: il risultato va passato in configure() tramite params["mesh"]. I punti geometrici
# (get_rabbit_silhouette_geometry sotto) sono condivisi con AnimalSilhouetteIcon (icona del
# filtro Fauna in WorldInfoPanel) — un solo posto definisce "che forma ha un coniglio", non
# due copie della stessa formula che potrebbero disallinearsi in futuro.
# Sagoma di una specie con le sue proporzioni e il suo colore (2026-10-28, richiesta utente): unico punto che sceglie
# la mesh per specie, usato dalla configurazione dei renderer della fauna (GameScene) e dalle visite degli animali seguiti
# per individuo (GameScene._sync_wild_animal_visit_bodies). null per una specie senza sagoma.
static func build_species_mesh(species: String) -> ArrayMesh:
	match species:
		"rabbit":
			return build_rabbit_mesh(RABBIT_BODY_LENGTH, RABBIT_BODY_WIDTH, RABBIT_EAR_LENGTH, RABBIT_EAR_WIDTH, RABBIT_COLOR)
		"deer":
			return build_deer_mesh(DEER_BODY_LENGTH, DEER_BODY_WIDTH, DEER_EAR_LENGTH, DEER_EAR_WIDTH, DEER_COLOR)
		"boar":
			return build_boar_mesh(BOAR_BODY_LENGTH, BOAR_BODY_WIDTH, BOAR_EAR_LENGTH, BOAR_EAR_WIDTH, BOAR_COLOR)
		"tarpan":
			return build_tarpan_mesh(TARPAN_BODY_LENGTH, TARPAN_BODY_WIDTH, TARPAN_EAR_LENGTH, TARPAN_EAR_WIDTH, TARPAN_COLOR)
		"wild_donkey":
			return build_wild_donkey_mesh(WILD_DONKEY_BODY_LENGTH, WILD_DONKEY_BODY_WIDTH, WILD_DONKEY_EAR_LENGTH, WILD_DONKEY_EAR_WIDTH, WILD_DONKEY_COLOR)
		"aurochs":
			return build_aurochs_mesh(AUROCHS_BODY_LENGTH, AUROCHS_BODY_WIDTH, AUROCHS_EAR_LENGTH, AUROCHS_EAR_WIDTH, AUROCHS_COLOR)
		"mouflon":
			return build_mouflon_mesh(MOUFLON_BODY_LENGTH, MOUFLON_BODY_WIDTH, MOUFLON_EAR_LENGTH, MOUFLON_EAR_WIDTH, MOUFLON_COLOR)
		"bezoar":
			return build_bezoar_mesh(BEZOAR_BODY_LENGTH, BEZOAR_BODY_WIDTH, BEZOAR_EAR_LENGTH, BEZOAR_EAR_WIDTH, BEZOAR_COLOR)
		"wolf":
			return build_wolf_mesh(WOLF_BODY_LENGTH, WOLF_BODY_WIDTH, WOLF_EAR_LENGTH, WOLF_EAR_WIDTH, WOLF_COLOR)
		"partridge":
			return build_partridge_mesh(PARTRIDGE_BODY_LENGTH, PARTRIDGE_BODY_WIDTH, PARTRIDGE_EAR_LENGTH, PARTRIDGE_EAR_WIDTH, PARTRIDGE_COLOR)
	return null


# Sagoma di una specie domestica: quella della selvatica d'origine, del colore dato (2026-11-03, cane). Oggi solo il lupo;
# una specie senza un suo caso tiene il colore della selvatica.
static func build_domestic_mesh(wild_species: String, color: Color) -> ArrayMesh:
	if wild_species == "wolf":
		return build_wolf_mesh(WOLF_BODY_LENGTH, WOLF_BODY_WIDTH, WOLF_EAR_LENGTH, WOLF_EAR_WIDTH, color)
	return build_species_mesh(wild_species)


static func build_rabbit_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_rabbit_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(RABBIT_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma DEER: stesso schema costruttivo di build_rabbit_mesh sopra (corpo a ventaglio + 2
# orecchie + coda, unico colore, unica SurfaceTool) ma con proporzioni/angoli propri (vedi
# costanti DEER_* in cima al file) — corpo quasi uniforme invece che a goccia, orecchie corte
# "all'erta" invece che lunghe e protese in avanti, coda più piccola. Stessa convenzione di
# asse locale +X = direzione di marcia.
static func build_deer_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_deer_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(DEER_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma BOAR: stesso schema costruttivo di build_rabbit_mesh/build_deer_mesh sopra, ma con
# body_front_width_ratio > body_rear_width_ratio (vedi costanti BOAR_* in cima al file) — l'unica
# specie oggi con la spalla più larga del muso invece che il contrario.
static func build_boar_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_boar_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(BOAR_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma TARPAN: stesso schema costruttivo delle altre, corpo più snello/allungato (vedi
# costanti TARPAN_* in cima al file) — la prima specie erbivora "vera" oltre a deer, distinta da
# quest'ultima per proporzioni più filiformi e orecchie più verticali.
static func build_tarpan_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_tarpan_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(TARPAN_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma WILD_DONKEY: stesso schema costruttivo di tarpan (equide, coda ellittica a due raggi),
# proporzioni proprie (vedi costanti WILD_DONKEY_* in cima al file) — corpo più piccolo e tozzo,
# orecchie molto più lunghe in proporzione.
static func build_wild_donkey_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_wild_donkey_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(WILD_DONKEY_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma AUROCHS: stesso schema costruttivo delle altre. Lo slot "orecchie" della pipeline
# generica è qui riusato per le corna (vedi costanti AUROCHS_EAR_* in cima al file) — nessuna
# nuova geometria introdotta, solo proporzioni/angoli diversi passati agli stessi parametri.
static func build_aurochs_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_aurochs_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(AUROCHS_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma MOUFLON: stesso schema costruttivo delle altre. Lo slot "orecchie" della pipeline
# generica è qui riusato per le corna, come per aurochs, ma angolate diversamente (vedi
# costanti MOUFLON_EAR_* in cima al file) per leggersi come corna che curvano all'indietro
# invece che protese in avanti.
static func build_mouflon_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_mouflon_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(MOUFLON_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma BEZOAR: stesso schema costruttivo delle altre. Lo slot "orecchie" della pipeline
# generica è qui riusato per le corna, come per aurochs/mouflon, ma con angolo vicino ai 90°
# (vedi costanti BEZOAR_EAR_* in cima al file) per leggersi come corna dritte invece che
# nettamente sweep in avanti o all'indietro.
static func build_bezoar_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_bezoar_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(BEZOAR_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma WOLF: stesso schema costruttivo delle altre (la pipeline non distingue predatori da
# prede) — corpo da canide con taper marcato (vedi costanti WOLF_* in cima al file), orecchie
# corte a punta, coda ellittica allungata (unica specie non-equide a riusare quel meccanismo a
# due raggi, vedi commento su WOLF_TAIL_RADIUS_X/Y).
static func build_wolf_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_wolf_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(WOLF_FIELD_BODY_LENGTH_PX, body_length)
	)


# Sagoma PARTRIDGE: stesso schema costruttivo delle altre. Lo slot "orecchie" della pipeline
# generica è qui riusato per le ALI RIPIEGATE (vedi costanti PARTRIDGE_* in cima al file), prima
# specie non-mammifero della pipeline — nessuna nuova geometria introdotta, solo proporzioni/
# angoli diversi passati agli stessi parametri, come già per corna/orecchie delle altre specie.
static func build_partridge_mesh(
	body_length: float, body_width: float, ear_length: float, ear_width: float, color: Color
) -> ArrayMesh:
	return _build_mesh_from_geometry(
		get_partridge_silhouette_geometry(body_length, body_width, ear_length, ear_width), color,
		_field_scale(PARTRIDGE_FIELD_BODY_LENGTH_PX, body_length)
	)


# Pubbliche (non prefissate _, a differenza delle altre helper statiche sotto): consumate anche
# da AnimalSilhouetteIcon, fuori da questa classe. Ritornano i punti 2D grezzi (corpo, le due
# orecchie come triangoli [base_a, base_b, tip], centro/raggio della coda) SENZA passare per una
# SurfaceTool — chi li consuma decide come disegnarli (build_*_mesh sotto li accumula in una
# ArrayMesh per il MultiMesh sul campo; AnimalSilhouetteIcon li disegna direttamente con _draw()).
static func get_rabbit_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		RABBIT_BODY_REAR_WIDTH_RATIO, RABBIT_BODY_FRONT_WIDTH_RATIO,
		RABBIT_EAR_ANCHOR_RATIO, RABBIT_EAR_ANCHOR_LATERAL_RATIO, RABBIT_EAR_ANGLE_FROM_HEADING,
		RABBIT_TAIL_ANCHOR_RATIO, RABBIT_TAIL_RADIUS, RABBIT_TAIL_RADIUS
	)


static func get_deer_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		DEER_BODY_REAR_WIDTH_RATIO, DEER_BODY_FRONT_WIDTH_RATIO,
		DEER_EAR_ANCHOR_RATIO, DEER_EAR_ANCHOR_LATERAL_RATIO, DEER_EAR_ANGLE_FROM_HEADING,
		DEER_TAIL_ANCHOR_RATIO, DEER_TAIL_RADIUS, DEER_TAIL_RADIUS
	)


static func get_boar_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		BOAR_BODY_REAR_WIDTH_RATIO, BOAR_BODY_FRONT_WIDTH_RATIO,
		BOAR_EAR_ANCHOR_RATIO, BOAR_EAR_ANCHOR_LATERAL_RATIO, BOAR_EAR_ANGLE_FROM_HEADING,
		BOAR_TAIL_ANCHOR_RATIO, BOAR_TAIL_RADIUS, BOAR_TAIL_RADIUS
	)


static func get_tarpan_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		TARPAN_BODY_REAR_WIDTH_RATIO, TARPAN_BODY_FRONT_WIDTH_RATIO,
		TARPAN_EAR_ANCHOR_RATIO, TARPAN_EAR_ANCHOR_LATERAL_RATIO, TARPAN_EAR_ANGLE_FROM_HEADING,
		TARPAN_TAIL_ANCHOR_RATIO, TARPAN_TAIL_RADIUS_X, TARPAN_TAIL_RADIUS_Y
	)


static func get_wild_donkey_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		WILD_DONKEY_BODY_REAR_WIDTH_RATIO, WILD_DONKEY_BODY_FRONT_WIDTH_RATIO,
		WILD_DONKEY_EAR_ANCHOR_RATIO, WILD_DONKEY_EAR_ANCHOR_LATERAL_RATIO, WILD_DONKEY_EAR_ANGLE_FROM_HEADING,
		WILD_DONKEY_TAIL_ANCHOR_RATIO, WILD_DONKEY_TAIL_RADIUS_X, WILD_DONKEY_TAIL_RADIUS_Y
	)


static func get_aurochs_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		AUROCHS_BODY_REAR_WIDTH_RATIO, AUROCHS_BODY_FRONT_WIDTH_RATIO,
		AUROCHS_EAR_ANCHOR_RATIO, AUROCHS_EAR_ANCHOR_LATERAL_RATIO, AUROCHS_EAR_ANGLE_FROM_HEADING,
		AUROCHS_TAIL_ANCHOR_RATIO, AUROCHS_TAIL_RADIUS, AUROCHS_TAIL_RADIUS
	)


static func get_mouflon_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		MOUFLON_BODY_REAR_WIDTH_RATIO, MOUFLON_BODY_FRONT_WIDTH_RATIO,
		MOUFLON_EAR_ANCHOR_RATIO, MOUFLON_EAR_ANCHOR_LATERAL_RATIO, MOUFLON_EAR_ANGLE_FROM_HEADING,
		MOUFLON_TAIL_ANCHOR_RATIO, MOUFLON_TAIL_RADIUS, MOUFLON_TAIL_RADIUS
	)


static func get_bezoar_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		BEZOAR_BODY_REAR_WIDTH_RATIO, BEZOAR_BODY_FRONT_WIDTH_RATIO,
		BEZOAR_EAR_ANCHOR_RATIO, BEZOAR_EAR_ANCHOR_LATERAL_RATIO, BEZOAR_EAR_ANGLE_FROM_HEADING,
		BEZOAR_TAIL_ANCHOR_RATIO, BEZOAR_TAIL_RADIUS, BEZOAR_TAIL_RADIUS
	)


static func get_wolf_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		WOLF_BODY_REAR_WIDTH_RATIO, WOLF_BODY_FRONT_WIDTH_RATIO,
		WOLF_EAR_ANCHOR_RATIO, WOLF_EAR_ANCHOR_LATERAL_RATIO, WOLF_EAR_ANGLE_FROM_HEADING,
		WOLF_TAIL_ANCHOR_RATIO, WOLF_TAIL_RADIUS_X, WOLF_TAIL_RADIUS_Y
	)


static func get_partridge_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float
) -> Dictionary:
	return _get_silhouette_geometry(
		body_length, body_width, ear_length, ear_width,
		PARTRIDGE_BODY_REAR_WIDTH_RATIO, PARTRIDGE_BODY_FRONT_WIDTH_RATIO,
		PARTRIDGE_EAR_ANCHOR_RATIO, PARTRIDGE_EAR_ANCHOR_LATERAL_RATIO, PARTRIDGE_EAR_ANGLE_FROM_HEADING,
		PARTRIDGE_TAIL_ANCHOR_RATIO, PARTRIDGE_TAIL_RADIUS, PARTRIDGE_TAIL_RADIUS
	)


static func _get_silhouette_geometry(
	body_length: float, body_width: float, ear_length: float, ear_width: float,
	body_rear_width_ratio: float, body_front_width_ratio: float,
	ear_anchor_ratio: float, ear_anchor_lateral_ratio: float, ear_angle_from_heading: float,
	tail_anchor_ratio: float, tail_radius_x: float, tail_radius_y: float
) -> Dictionary:
	var body_points := PackedVector2Array()
	for i in range(BODY_SEGMENTS):
		var angle: float = (float(i) / float(BODY_SEGMENTS)) * TAU
		# t: 0 sul punto più posteriore (-X), 1 sul punto più anteriore/muso (+X) — modula il
		# raggio Y così il corpo si legge come una goccia affusolata invece di un'ellisse.
		var t: float = (cos(angle) + 1.0) / 2.0
		var width_scale: float = lerp(body_rear_width_ratio, body_front_width_ratio, t)
		body_points.append(Vector2(cos(angle) * body_length, sin(angle) * body_width * width_scale))

	var anchor_x: float = body_length * ear_anchor_ratio
	var ears: Array = []
	for side in [-1.0, 1.0]:
		var ear_dir: Vector2 = Vector2.RIGHT.rotated(side * ear_angle_from_heading)
		var anchor := Vector2(anchor_x, side * body_width * ear_anchor_lateral_ratio)
		var perpendicular := ear_dir.rotated(PI / 2.0)
		var base_a := anchor - perpendicular * (ear_width / 2.0)
		var base_b := anchor + perpendicular * (ear_width / 2.0)
		var tip := anchor + ear_dir * ear_length
		ears.append([base_a, base_b, tip])

	return {
		"body_points": body_points,
		"ears": ears,
		"tail_center": Vector2(-body_length * tail_anchor_ratio, 0.0),
		# Due raggi invece di uno: X lungo l'asse del corpo (avanti/indietro), Y trasversale —
		# stesso principio già usato dal corpo sopra (body_length su X, body_width*width_scale su
		# Y). Un cerchio perfetto (rabbit/deer/boar) è semplicemente il caso radius_x==radius_y;
		# solo tarpan oggi li differenzia per una coda allungata invece che un batuffolo tondo.
		"tail_radius_x": tail_radius_x,
		"tail_radius_y": tail_radius_y,
	}


# Dimensione sul campo (2026-09-25, richiesta utente — scala grafica umani/animali): lunghezza TOTALE
# del corpo di un adulto, in pixel a schermo (10 px = 1 microcella; un umano adulto misura ~2.2 px
# nella direzione di marcia, vedi HumanIndividualView.BASE_DRAW_SCALE). Sostituisce la vecchia scala
# unica WORLD_MESH_SCALE (0.6): ogni build_*_mesh ricava la propria scala come
# lunghezza_px / (2 × <SPECIE>_BODY_LENGTH) — le costanti BODY_LENGTH sono SEMIASSI — e la applica a
# TUTTA la geometria (corpo, larghezza, orecchie/corna/ali, coda), quindi la sagoma non si deforma.
# Le costanti di forma per specie restano invariate: sono condivise con AnimalSilhouetteIcon (icona
# del filtro Fauna), che adatta la sagoma al proprio riquadro e quindi non cambia dimensione.
# La scala per fascia d'età (size_multiplier_by_age) si applica sopra, per istanza.
const PARTRIDGE_FIELD_BODY_LENGTH_PX: float = 1.8
const RABBIT_FIELD_BODY_LENGTH_PX: float = 2.0
const BEZOAR_FIELD_BODY_LENGTH_PX: float = 3.5
const MOUFLON_FIELD_BODY_LENGTH_PX: float = 3.5
const BOAR_FIELD_BODY_LENGTH_PX: float = 4.5
# Lupo 4.5 -> 3.0 (2026-10-30, richiesta utente: troppo grande accanto agli umani).
const WOLF_FIELD_BODY_LENGTH_PX: float = 3.0
const DEER_FIELD_BODY_LENGTH_PX: float = 5.0
const WILD_DONKEY_FIELD_BODY_LENGTH_PX: float = 6.0
const TARPAN_FIELD_BODY_LENGTH_PX: float = 6.0
const AUROCHS_FIELD_BODY_LENGTH_PX: float = 7.0


# Scala che porta un corpo di semiasse `body_length` (unità di forma) a `field_body_length_px` pixel.
static func _field_scale(field_body_length_px: float, body_length: float) -> float:
	if body_length <= 0.0:
		return 1.0
	return field_body_length_px / (2.0 * body_length)


static func _build_mesh_from_geometry(geometry: Dictionary, color: Color, scale: float) -> ArrayMesh:
	var scaled := _scale_geometry(geometry, scale)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(color)

	_append_fan_triangles(st, scaled["body_points"])
	for ear in scaled["ears"]:
		_append_triangle(st, ear[0], ear[1], ear[2])

	var tail_center: Vector2 = scaled["tail_center"]
	var tail_radius_x: float = scaled["tail_radius_x"]
	var tail_radius_y: float = scaled["tail_radius_y"]
	var tail_points := PackedVector2Array()
	for i in range(TAIL_SEGMENTS):
		var angle: float = (float(i) / float(TAIL_SEGMENTS)) * TAU
		tail_points.append(tail_center + Vector2(cos(angle) * tail_radius_x, sin(angle) * tail_radius_y))
	_append_fan_triangles(st, tail_points, tail_center)

	return st.commit()


# Scala uniforme di tutta la geometria (corpo, orecchie/corna/ali, coda) di uno stesso fattore,
# così le proporzioni relative tra le parti di una specie — e tra specie diverse (un aurochs
# resta più grande di un coniglio) — restano invariate, cambia solo la scala assoluta.
static func _scale_geometry(geometry: Dictionary, scale: float) -> Dictionary:
	var scaled_body := PackedVector2Array()
	for point in geometry["body_points"]:
		scaled_body.append(point * scale)

	var scaled_ears: Array = []
	for ear in geometry["ears"]:
		scaled_ears.append([ear[0] * scale, ear[1] * scale, ear[2] * scale])

	return {
		"body_points": scaled_body,
		"ears": scaled_ears,
		"tail_center": geometry["tail_center"] * scale,
		"tail_radius_x": geometry["tail_radius_x"] * scale,
		"tail_radius_y": geometry["tail_radius_y"] * scale,
	}


static func _append_fan_triangles(st: SurfaceTool, points: PackedVector2Array, center: Vector2 = Vector2.ZERO) -> void:
	var center_v3 := Vector3(center.x, center.y, 0.0)
	var count := points.size()
	for i in range(count):
		var a := Vector3(points[i].x, points[i].y, 0.0)
		var b := Vector3(points[(i + 1) % count].x, points[(i + 1) % count].y, 0.0)
		st.add_vertex(center_v3)
		st.add_vertex(a)
		st.add_vertex(b)


static func _append_triangle(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2) -> void:
	st.add_vertex(Vector3(a.x, a.y, 0.0))
	st.add_vertex(Vector3(b.x, b.y, 0.0))
	st.add_vertex(Vector3(c.x, c.y, 0.0))
