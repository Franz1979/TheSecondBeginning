class_name BuildingModels3D
extends RefCounted

# Oggetto 3D: gli edifici di UNA cella che hanno modelli Blender (.glb in render3d/assets/models/buildings/, ricette in
# SOURCES_PER_GIOCO/blender/scripts/). Un modello per fase: indice = fase di BuildingConstructionStage (0 = cantiere non
# allestito, 1..N fasi del lavoro), l'ultimo = edificio finito. Se manca il modello di una fase, quell'edificio non si
# disegna (più avanti: cantiere generico). Modelli in metri: x 0,1 (1 microcella = 10 m). Porta verso -Z del modello.

const MODEL_SCALE := 0.1
const MODEL_DIR := "res://render3d/assets/models/buildings/"
const MODELS := {
	# Fase 0 (piazzato, non allestito): nessun modello, solo il cartello — non ha ancora portato niente nessuno.
	"stick_tent": ["", "stick_tent_1_struttura", "stick_tent_2_copertura", "stick_tent_3_finita"],
	# Tenda di pelli (2026-11-23): stesse soglie della tenda di rami ([0.0, 0.4] in hide_tent.tres), un po' più grande.
	"hide_tent": ["", "hide_tent_1_struttura", "hide_tent_2_copertura", "hide_tent_3_finita"],
	"stacked_stones": ["", "stacked_stones_1_base", "stacked_stones_2_meta", "stacked_stones_3_finita"],
	# waste_pit.tres non ha soglie: tutto lo scavo è fase 1.
	"waste_pit": ["", "waste_pit_1_scavo", "waste_pit_2_finita"],
	# Macerie di un edificio crollato (2026-11-23, SOURCES_PER_GIOCO/blender/scripts/rubble.py): compaiono già intere, una
	# fase sola. Lo stesso modello va sopra i cantieri coi detriti dei ceppi (site_debris, _add_site_debris).
	"rubble": ["", "rubble"],
	# drying_rack.tres non ha soglie: tutto il lavoro è fase 1. Il finito è vuoto: i carichi li appende _add_rack_loads.
	"drying_rack": ["", "drying_rack_1_cantiere", "drying_rack_2_finito"],
	# deposit_site.tres non ha soglie: tutto il lavoro è fase 1. Il finito è solo il contorno di bastoni a terra: i mucchi
	# nei 9 posti al centro li mette Piles3D (SOURCES_PER_GIOCO/blender/scripts/deposit_site.py).
	"deposit_site": ["", "deposit_site_1_cantiere", "deposit_site_2_finito"],
	# pebble_circle.tres non ha soglie: tutto il lavoro è fase 1 (mucchio di sassolini e primi sassi posati).
	"pebble_circle": ["", "pebble_circle_1_cantiere", "pebble_circle_2_finito"],
	# Cerchio delle stelle e cerchio del consiglio (2026-11-28, SOURCES_PER_GIOCO/blender/scripts/star_circle.py, 2x2): i
	# .tres non hanno soglie. Anello di 12 pietre in piedi e pietra di chi parla; il consiglio (miglioramento) con le 6 sedute.
	"star_circle": ["", "star_circle_1_cantiere", "star_circle_2_finito"],
	"council_circle": ["", "council_circle_1_cantiere", "council_circle_2_finito"],
	# Orto delle prove e capanna degli attrezzi agricoli (2026-11-28, trial_garden.py e farmer_hut.py, 1x1): .tres senza
	# soglie. Le piantine dell'orto non sono nel modello (da fare a parte); gli attrezzi pronti della capanna li mette
	# _add_fuel_piles (FARMER_TOOL_BY_RESOURCE).
	"trial_garden": ["", "trial_garden_1_cantiere", "trial_garden_2_finito"],
	"farmer_hut": ["", "farmer_hut_1_cantiere", "farmer_hut_2_finita"],
	# Forno d'argilla (2026-11-28, clay_oven.py, 1x1): .tres senza soglie. Cupola con la bocca a sud (porta) e il buco del
	# fumo; niente fuoco né fumo per ora.
	"clay_oven": ["", "clay_oven_1_cantiere", "clay_oven_2_finito"],
	# Casa delle granaglie (2026-11-28, small_granary.py, 2x1, alla buona): .tres senza soglie. Granaio a cesto
	# impiastricciato d'argilla su pietre a ovest, capanna a graticcio con la porta a sud a est; granaglie coperte.
	"small_granary": ["", "small_granary_1_cantiere", "small_granary_2_finito"],
	# Pagliaio (2026-11-28, haystack.py, 1x1): .tres senza soglie. Quattro pali con la base di rami; i covoni li mette
	# _add_fuel_piles (HAYSTACK_STACKS), uno per posto, a quarti (HaystackShape.rack_level).
	"haystack": ["", "haystack_1_cantiere", "haystack_2_finito"],
	# Campo con capanno (2026-11-28, field.py): montato a pezzi seguendo le microcelle vere (FIELD_TYPE, _field_mesh); i
	# nomi qui segnano solo le fasi (cantiere, finito). Appezzamento (1x1): modello normale finché non entra nel campo.
	"field": ["", "field_cantiere", "field_finito"],
	"field_plot": ["", "field_plot_1_cantiere", "field_plot_2_finito"],
	# Prato da foraggio (2026-12-02, hay_meadow.py): montato a pezzi come il campo (MEADOW_TYPE, _meadow_mesh), l'erba per
	# lotto col suo stadio. Appezzamento (1x1): modello normale finché non entra nel prato.
	"hay_meadow": ["", "hay_meadow_cantiere", "hay_meadow_cantiere_2", "hay_meadow_finito"],
	"hay_meadow_plot": ["", "hay_meadow_plot_1_cantiere", "hay_meadow_plot_2_finito"],
	# Filatoio (2026-11-28, spinning_hut.py, 1x1): .tres senza soglie. Capanna a graticcio alla buona, fuori la rocca col
	# fuso, il ceppo e il paletto con la matassa.
	"spinning_hut": ["", "spinning_hut_1_cantiere", "spinning_hut_2_finita"],
	# campfire.tres non ha soglie. Il finito è vuoto qui: pietre e legna (per stato) le mette HearthFire3D, coi suoi effetti.
	"campfire": ["", "campfire_1_cantiere", ""],
	# smokehouse.tres non ha soglie: tutto il lavoro è fase 1. Il finito è vuoto: carichi appesi (_add_rack_loads), catasta
	# (_add_fuel_piles) e fuoco (Hearth3D, senza le sue pietre) secondo lo stato vero.
	"smokehouse": ["", "smokehouse_1_cantiere", "smokehouse_2_finito"],
	# stone_ford.tres non ha soglie: tutto il lavoro è fase 1. Nessun .glb: la forma la compone ford_mesh coi sassi del
	# gioco (FORD_STONES); i nomi qui servono solo a contare le fasi.
	"stone_ford": ["", "stone_ford_1_cantiere", "stone_ford_2_finito"],
	# earthwork.tres non ha soglie: tutto il lavoro è fase 1. La forma la compone _earthwork_mesh dai pezzi secondo i vicini;
	# i nomi qui servono solo a contare le fasi.
	"earthwork": ["", "earthwork_1_cantiere", "earthwork_2_finito"],
	# palisade.tres non ha soglie: tutto il lavoro è fase 1. La forma la compone _palisade_mesh (argine, pali dalla parte
	# della direzione dell'edificio, mucchio del cantiere); i nomi qui servono solo a contare le fasi.
	"palisade": ["", "palisade_cantiere", "palisade_finito"],
	# gate.tres non ha soglie: tutto il lavoro è fase 1. Finito: aperto, o chiuso (GATE_CLOSED) se il 2D lo ha chiuso.
	"gate": ["", "gate_cantiere", "gate_aperto"],
	# stream_barrier.tres non ha soglie: tutto il lavoro è fase 1. La forma la compone _stream_barrier_mesh dai pezzi per
	# lato (STREAM_BARRIER_*); i nomi qui servono solo a contare le fasi.
	"stream_barrier": ["", "stream_barrier_cantiere", "stream_barrier_finito"],
	# Capanna dell'attrezzaio (2026-11-23): soglie [0.0, 0.4] in toolmaker_hut.tres come le tende. Il finito ha la
	# rastrelliera vuota: gli attrezzi pronti li mette _add_fuel_piles (TOOLMAKER_TOOL_BY_RESOURCE).
	"toolmaker_hut": ["", "toolmaker_hut_1_struttura", "toolmaker_hut_2_copertura", "toolmaker_hut_3_finita"],
	# Deposito coperto (2026-11-23): soglie [0.0, 0.4] in covered_depot.tres. Solo la tettoia: i mucchi nei 9 posti li
	# mette Piles3D, come per il sito di deposito.
	"covered_depot": ["", "covered_depot_1_pali", "covered_depot_2_telaio", "covered_depot_3_finito"],
	# Cumulo sepolcrale (2026-11-23): soglie [0.0, 0.4] in burial.tres. Uguale qualunque sia il numero dei sepolti.
	"burial": ["", "burial_1_scavo", "burial_2_tumulo", "burial_3_finito"],
	# Ceppo dell'insegnamento (2026-11-27, teaching_stump.py): teaching_stump.tres non ha soglie, tutto il lavoro è fase 1
	# (ceppo grezzo e pietre ammucchiate); finito: ceppo spianato davanti, sei banchi di due lastre verso la direzione.
	"teaching_stump": ["", "teaching_stump_1_cantiere", "teaching_stump_2_finito"],
	# Capanna del guaritore (2026-11-27, healer_hut.py): soglie [0.0, 0.4] in healer_hut.tres come le altre capanne. Il
	# fuoco degli infusi lo mette Hearth3D (MODEL_HEARTHS), con le regole di tutti i focolari.
	"healer_hut": ["", "healer_hut_1_struttura", "healer_hut_2_copertura", "healer_hut_3_finita"],
	# Capanna del vasaio (2026-11-27, potter_hut.py): soglie [0.0, 0.4] in potter_hut.tres. Il fuoco della fossa di cottura
	# lo mette Hearth3D (MODEL_HEARTHS), con le regole di tutti i focolari.
	"potter_hut": ["", "potter_hut_1_struttura", "potter_hut_2_pareti", "potter_hut_3_finita"],
	# Tettoia dell'acqua (2026-11-27, water_shelter.py): water_shelter.tres non ha soglie, tutto il lavoro è fase 1. Il
	# finito è senza giare: le mette _add_shelter_jars, una per giara del 2D.
	"water_shelter": ["", "water_shelter_1_cantiere", "water_shelter_2_finito"],
	# Recinto di addomesticazione (2026-11-27, domestication_pen.py): il .tres non ha soglie, tutto il lavoro è il cantiere;
	# finito con steccato, cancello chiuso e mangiatoia col fieno nell'angolo nord-ovest come il 2D.
	"domestication_pen": ["", "domestication_pen_1_cantiere", "domestication_pen_2_finito"],
	# Stalla (2026-11-27, stable.py): grande recinto su tutta l'area e tettoia piccola a nord (richiesta utente: povera,
	# quasi tutta spazio aperto); soglie [0.0, 0.4] in stable.tres come le capanne. Gli animali non sono nel modello.
	"stable": ["", "stable_1_struttura", "stable_2_pareti", "stable_3_finita"],
	# Tettoia delle gabbie (2026-11-27, cage_shelter.py, x specchiate come la tettoia dell'acqua): 20 gabbie sempre vuote
	# come nel 2D (gli animali presi vivi sono quelli del gioco); il .tres non ha soglie, tutto il lavoro è il cantiere.
	"cage_shelter": ["", "cage_shelter_1_cantiere", "cage_shelter_2_finito"],
	# Conigliera (2026-11-28, rabbit_hutch.py, x specchiate): steccato basso con le pietre attorno a tutti i 20 x 10 m,
	# tana tonda piccola a ovest (richiesta utente: povera, dentro il recinto); niente soglie. Gli animali non sono nel modello.
	"rabbit_hutch": ["", "rabbit_hutch_1_cantiere", "rabbit_hutch_2_finito"],
	# Pollaio (2026-11-28, chicken_coop.py, x specchiate): recinto alto di bastoni con la rete di fibra attorno a tutti i
	# 20 x 10 m, casetta piccola su pali a ovest con scaletta e nidi; niente soglie. Gli animali non sono nel modello.
	"chicken_coop": ["", "chicken_coop_1_cantiere", "chicken_coop_2_finito"],
	# Spiazzo delle feste (2026-11-23, 2x2): soglie [0.0, 0.4] in feast_ground.tres. Il finito non ha il fuoco: lo mette
	# Hearth3D (focolare con le sue pietre), acceso durante il banchetto.
	"feast_ground": ["", "feast_ground_1_mucchi", "feast_ground_2_cerchio", "feast_ground_3_finito"],
	# Capanna (2026-11-25, SOURCES_PER_GIOCO/blender/scripts/hut.py): soglie [0.0, 0.4] in hut.tres come le tende. Parete di
	# graticcio, tetto di pelli col foro del fumo, recinto col cancello aperto come nel 2D.
	"hut": ["", "hut_1_struttura", "hut_2_pareti", "hut_3_finita"],
	# Capanna del capo villaggio (2026-12-08, 2x2, SOURCES_PER_GIOCO/blender/scripts/chief_hut.py): soglie [0.0, 0.4] in
	# chief_hut.tres. Tenda conica di pelli alta 10 m con la fascia ocra, pennacchio in cima, portico d'accoglienza davanti
	# alla porta, recinto tondo col cancello aperto come nel 2D. La terra battuta sotto la mette il terreno.
	"chief_hut": ["", "chief_hut_1_struttura", "chief_hut_2_copertura", "chief_hut_3_finita"],
	# Capanna magazzino (2026-11-25, SOURCES_PER_GIOCO/blender/scripts/storage_hut.py): soglie [0.0, 0.4] in storage_hut.tres.
	# Chiusa, tetto a due falde di pelli: le risorse dentro non si vedono (magazzino coperto).
	"storage_hut": ["", "storage_hut_1_struttura", "storage_hut_2_pareti", "storage_hut_3_finita"],
	# Legnaia (2026-11-25, 2x1, SOURCES_PER_GIOCO/blender/scripts/woodshed.py): soglie [0.0, 0.4] in woodshed.tres. Tettoia
	# con la catasta fissa (come nel 2D, non segue la legna vera) e spiazzo recintato col ceppo.
	"woodshed": ["", "woodshed_1_struttura", "woodshed_2_tettoia", "woodshed_3_finita"],
	# Capanna del trappoliere (2026-11-25, SOURCES_PER_GIOCO/blender/scripts/trapper_hut.py): soglie [0.0, 0.4] in
	# trapper_hut.tres. Riparo di frasche, rastrelliera coi lacci, gabbie e nassa fisse come nel 2D.
	"trapper_hut": ["", "trapper_hut_1_struttura", "trapper_hut_2_copertura", "trapper_hut_3_finita"],
	# Capanna del vestiario (2026-11-26, SOURCES_PER_GIOCO/blender/scripts/clothing_hut.py): soglie [0.0, 0.4] in
	# clothing_hut.tres. Capanna di pelli a campana e telaio con la pelle tesa, come nel 2D.
	"clothing_hut": ["", "clothing_hut_1_struttura", "clothing_hut_2_copertura", "clothing_hut_3_finita"],
	# Porta travois (2026-11-26, SOURCES_PER_GIOCO/blender/scripts/travois_rack.py): travois_rack.tres non ha soglie, tutto il
	# lavoro è fase 1. Il finito è la staccionata vuota: i travois appoggiati li mette _add_rack_travois.
	"travois_rack": ["", "travois_rack_1_cantiere", "travois_rack_2_finito"],
	# Sentiero di ciottoli (2026-11-26, SOURCES_PER_GIOCO/blender/scripts/pebble_path.py): pebble_path.tres non ha soglie.
	# Cantiere = il mucchio di sassolini; il finito lo compone _path_mesh dai pezzi secondo i vicini (i nomi qui servono
	# solo a contare le fasi).
	"pebble_path": ["", "pebble_path_cantiere", "pebble_path_finito"],
}

# Fumo delle case riscaldate (2026-11-25, richiesta utente: come gli sbuffi del 2D, "heated" della voce del 2D): solo gli
# sbuffi dal foro del tetto, niente fiamma né luce (il fuoco è dentro). Tipo -> altezza del foro sopra il terreno, in
# microcelle (cima del modello in metri x MODEL_SCALE).
# Capanna del capo: foro del fumo dove finisce la copertura (COVER_TOP 0,86 × 10 m).
# Forno d'argilla (2026-12-10, richiesta utente): fuma dal buco in cima alla cupola (clay_oven.py, ~2,56 m) mentre cuoce
# (BAKING_SMOKE_TYPES: "smoking" della voce del 2D invece di "heated", vedi GameStateReader).
const HEATED_SMOKE_TOP := {"hut": 0.52, "chief_hut": 0.86, "clay_oven": 0.26}
const BAKING_SMOKE_TYPES: Array[String] = ["clay_oven"]
const HEATED_SMOKE_AMOUNT := 8
const HEATED_SMOKE_OPACITY := 0.28
const HEATED_SMOKE_VELOCITY := 0.45
const HEATED_SMOKE_SIZE := 0.45
# Forno che cuoce (2026-12-13, richiesta utente: fumo poco visibile): più sbuffi e più densi delle case riscaldate;
# velocità e misura restano quelle di HEATED_SMOKE.
const BAKING_SMOKE_AMOUNT := 12
const BAKING_SMOKE_OPACITY := 0.4

# Vallo di terra (2026-11-23, SOURCES_PER_GIOCO/blender/scripts/earthwork.py): edificio lineare, un pezzo per microcella
# composto come nel 2D (LinearShape) dalla maschera dei vicini ("linear_neighbors" del 2D): angolo girato per la sua
# coppia di lati, altrimenti cumulo più un braccio per lato. Pezzi modellati col nord a -Z (braccio verso nord, angolo
# tra nord ed est): il modello non si gira con la porta. Cantiere: la stessa forma schiacciata in altezza.
const EARTHWORK_TYPE := "earthwork"
const EARTHWORK_CENTER := "earthwork_centro"
const EARTHWORK_ARM := "earthwork_braccio"
const EARTHWORK_CORNER := "earthwork_angolo"
# Maschera dell'angolo -> quarti di giro in senso orario dal pezzo "angolo" (nord+est). Bit: N 1, E 2, S 4, O 8.
const EARTHWORK_CORNER_TURNS := {0b0011: 0, 0b0110: 1, 0b1100: 2, 0b1001: 3}
# Pezzo dritto (2026-12-05): con i vicini su due lati opposti l'argine intero da bordo a bordo, senza il cumulo in mezzo
# (gobba e arco a ogni microcella). Maschera -> quarti di giro dal pezzo "dritto" (nord-sud).
const EARTHWORK_STRAIGHT := "earthwork_dritto"
const EARTHWORK_STRAIGHT_TURNS := {0b0101: 0, 0b1010: 1}
# Varianti dell'angolo (2026-12-05): cumulo solo dove serve. Bit 1 = cumulo al capo nord del pezzo, 2 = al capo est;
# su un capo il cui vicino è un angolo di vallo che continua la stessa diagonale niente cumulo (i due tratti combaciano
# da soli, i cumuli sovrapposti facevano una righetta a ogni microcella). Vedi _earthwork_corner_domes.
const EARTHWORK_CORNER_VARIANTS := {3: "earthwork_angolo", 1: "earthwork_angolo_n", 2: "earthwork_angolo_e", 0: "earthwork_angolo_nudo"}
const EARTHWORK_CANTIERE_HEIGHT := 0.45   # CANTIERE_HEIGHT della ricetta
static var _earthwork_meshes: Dictionary = {}

# Sentiero di ciottoli (2026-11-26): lineare come il vallo, stessi pezzi (centro, braccio, angolo col nord a -Z) e stessa
# composizione dalla maschera dei vicini (EARTHWORK_CORNER_TURNS); il cantiere è un mucchio solo, uguale per ogni maschera.
const PATH_TYPE := "pebble_path"
const PATH_CENTER := "pebble_path_centro"
const PATH_ARM := "pebble_path_braccio"
const PATH_CORNER := "pebble_path_angolo"
const PATH_CANTIERE := "pebble_path_cantiere"
static var _path_meshes: Dictionary = {}

# Palizzata (2026-11-26, SOURCES_PER_GIOCO/blender/scripts/palisade.py): lineare come il vallo. Argine: dal 2026-12-05
# (idea dell'utente) è il vallo stesso, composto da _earthwork_mesh (dritto, angoli con o senza cumuli), così dove la
# palizzata incontra il vallo l'argine continua uguale (prima era più basso e stretto: gradino e sezione aperta); i
# pezzi palisade_banco_* non si usano più. Sopra, per ogni braccio, la fila di pali
# inclinata dalla parte che dà il 2D (PalisadeShape.lean_signature con la direzione dell'edificio): variante "a" se i
# pali sporgono verso il "di lato" del pezzo girato (quello del 2D per il braccio, PALISADE_CORNER_ACROSS girato per
# l'angolo), "b" altrimenti. Pezzo isolato: tre pali girati verso la direzione. Cantiere: argine schiacciato
# (EARTHWORK_CANTIERE_HEIGHT) e mucchio di pali, rami e corda.
const PALISADE_TYPE := "palisade"
const PALISADE_STAKES_ARM := "palisade_pali_braccio_"
const PALISADE_STAKES_CORNER := "palisade_pali_angolo_"
const PALISADE_STAKES_ISOLATED := "palisade_pali_isolato"
const PALISADE_CANTIERE := "palisade_cantiere"
const PALISADE_CORNER_ACROSS := Vector2(-0.70710678, 0.70710678)   # 2D (y verso sud): verso il centro della microcella
static var _palisade_meshes: Dictionary = {}

# Sbarramento sul ruscello (2026-12-13, SOURCES_PER_GIOCO/blender/scripts/stream_barrier.py): lineare come la palizzata ma
# senza argine, pali dritti piantati nel letto del ruscello. Pezzi per lato come il sentiero: braccio girato per lato,
# angolo girato per la sua coppia di lati, isolato (fila est-ovest); il cantiere ha gli stessi pezzi con suffisso
# _cantiere (i primi pali piantati). Messo alla quota del letto (_ford_ground, come il guado), non piegato sul terreno:
# i pali entrano 1,5 m sotto l'origine, così restano piantati anche dove la microcella sale verso le rive.
const STREAM_BARRIER_TYPE := "stream_barrier"
const STREAM_BARRIER_ARM := "stream_barrier_braccio"
const STREAM_BARRIER_CORNER := "stream_barrier_angolo"
const STREAM_BARRIER_ISOLATED := "stream_barrier_isolato"
const STREAM_BARRIER_SITE_SUFFIX := "_cantiere"
static var _stream_barrier_meshes: Dictionary = {}

# Campo con capanno (2026-11-28, SOURCES_PER_GIOCO/blender/scripts/field.py): non ha forma fissa (il 3x3 di base più gli
# appezzamenti entrati), quindi si monta coi pezzi come FieldShape.draw, sulle celle NON ruotate ("field_cells" del 2D,
# FieldShape.base_cells_of) e poi si gira con la porta come ogni edificio. Ogni pezzo ha l'origine al centro della sua
# microcella: terra a solchi (liscia nel cantiere), il capanno sulla cella SHED_CELL; solo da finito, un tratto di
# recinto su ogni lato che dà fuori dal campo (girato per lato, il pezzo è fatto per il nord), il cancellino sul lato nord
# di GATE_CELL, un paletto per capo di tratto senza doppioni.
const FIELD_TYPE := "field"
const FIELD_SOIL := "field_terra"
const FIELD_SOIL_FLAT := "field_terra_liscia"
const FIELD_SHED := ["field_capanno_1_cantiere", "field_capanno_2_finito"]
const FIELD_FENCE := "field_recinto"
const FIELD_FENCE_GATE := "field_recinto_cancello"
const FIELD_STAKE := "field_paletto"
const FIELD_CELL_METERS := 10.0
const FIELD_FENCE_INSET := 0.6            # FieldShape.FENCE_INSET
const FIELD_SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]   # N E S O
static var _field_meshes: Dictionary = {}

# Prato da foraggio (2026-12-02, SOURCES_PER_GIOCO/blender/scripts/hay_meadow.py): come il campo, sulle celle NON ruotate
# del 5x5 più gli appezzamenti; il capanno su SHED_CELL, da finito il recinto a X sui lati esterni.
# Erba a TAPPETO (2026-12-08, richiesta utente, proposta B di hay_meadow_review.py): prima un cuscino col suo colore e la
# sua gonna per lotto, che faceva la scacchiera anche da finito. Ora un tappeto fatto da codice (_meadow_patch), altezza
# e colore di ogni punto sfumati fra i centri dei lotti (bilineare), così lotti allo stesso stadio sono un prato solo e
# fra stadi diversi c'è un pendio morbido; scende a terra solo verso fuori e verso il capanno; sopra, fili fitti (trama).
# Stadi (GameStateReader.meadow_stage): rasa = stoppia chiara a strisce, crescita = verde, pronto = color fieno con le
# spighe (si falcia quando è color fieno: verde-oliva dal 2026-12-09, richiesta utente, C di meadow_ready_review.py,
# uguale al fieno del mucchio e dei covoni). Cantiere (2026-12-08, utente: come il campo): solo terra arata a solchi su una
# parte dei lotti, che cresce con le due fasi (hay_meadow.tres, construction_stage_thresholds: un terzo, poi due terzi);
# dove non si è ancora arato niente, si vede il terreno normale. Il capanno non ha più il suo prato a quadretti.
const MEADOW_TYPE := "hay_meadow"
const MEADOW_SHED := ["hay_meadow_capanno_1_cantiere", "hay_meadow_capanno_2_finito"]
const MEADOW_FENCE := "hay_meadow_recinto"
const MEADOW_BASE_SIZE := Vector2i(5, 5)
# Tipi di tappeto per lotto: i tre stadi del prato finito (stesso ordine di CultivationService.MeadowLook), i due del
# cantiere (WILD non più usato: lì niente tappeto) e l'inverno (2026-12-08: erba bassa verde spento e un po' secca).
enum MeadowKind { STUBBLE, GROWING, HAY, WILD, TILLED, WINTER }
const MEADOW_HEIGHT: Array[float] = [0.12, 0.55, 1.0, 0.15, 0.03, 0.25]       # m, tetto del tappeto
# Falciato: terra secca bruna, tinta unita (2026-12-08, richiesta utente: brullo, non verde né giallo come il fieno).
const MEADOW_COLOR: Array[Color] = [Color(0.55, 0.46, 0.30), Color(0.34, 0.56, 0.19), Color(0.62, 0.62, 0.36),
	Color(0.25, 0.44, 0.14), Color(0.46, 0.34, 0.21), Color(0.45, 0.48, 0.28)]
const MEADOW_DARK: Array[Color] = [Color(0.50, 0.42, 0.27), Color(0.25, 0.44, 0.14), Color(0.47, 0.49, 0.26),
	Color(0.20, 0.36, 0.12), Color(0.33, 0.24, 0.14), Color(0.36, 0.38, 0.22)]
const MEADOW_LIGHT: Array[Color] = [Color(0.59, 0.49, 0.32), Color(0.46, 0.66, 0.26), Color(0.72, 0.71, 0.46),
	Color(0.34, 0.56, 0.19), Color(0.54, 0.41, 0.26), Color(0.54, 0.55, 0.34)]
const MEADOW_STRIPES: Array[float] = [0.0, 0.0, 0.0, 0.0, 1.6, 0.0]          # file della falce / solchi, larghe 1,5 m
const MEADOW_HEADS: Array[float] = [0.0, 0.0, 1.0, 0.0, 0.0, 0.0]            # spighe chiare in cima ai fili
const MEADOW_HEAD_COLOR := Color(0.80, 0.76, 0.52)
const MEADOW_SHED_GROUND := Color(0.40, 0.46, 0.24)
const MEADOW_GRID := 16                   # quadrati per lato di lotto (passo 0,625 m)
const MEADOW_FADE := 0.9                  # m: discesa a terra verso fuori e il capanno
const MEADOW_BLADES := 130                # fili per lotto
const MEADOW_PATCH_CACHE_MAX := 3000
static var _meadow_patches: Dictionary = {}
static var _meadow_material: StandardMaterial3D

# Cancello (2026-11-27, SOURCES_PER_GIOCO/blender/scripts/gate.py): un modello intero per microcella con l'asse del
# varco lungo X e le ante aperte verso -Z; si gira con -Z verso GateShape.open_side (dai vicini e dalla direzione
# dell'edificio, come il 2D), così l'asse cade dove lo mette il 2D. Chiuso ("gate_open" del 2D falso): GATE_CLOSED.
const GATE_TYPE := "gate"
const GATE_CLOSED := "gate_chiuso"

# Guado di pietre (2026-11-22, richiesta utente: pietre come quelle del gioco, più distanziate del 2D): i sassi Quaternius
# della vista 3D (Pebble3D, render3d/assets/models/rocks/, larghi circa FORD_PEBBLE_WIDTH m) ingranditi, più spessi
# (FORD_VERTICAL) e affondati (FORD_SINK) perché sporgano di circa 30 cm anche dove la riva scende verso l'acqua. Stessi
# numeri della scena di revisione SOURCES_PER_GIOCO/blender/scripts/stone_ford.py (STONES, HEAP), qui con z = -y del
# Blender. Fila lungo z: l'edificio si gira di traverso al ruscello (StreamMicrocellService.ford_angle, come il 2D, letto
# da GameStateReader come direzione della "porta"). Per pietra: x, z, sasso, larghezza (m), rotazione (gradi).
const FORD_TYPE := "stone_ford"
const FORD_ROCKS_DIR := "res://render3d/assets/models/rocks/"
const FORD_STONES := [
	[0.35, 3.9, "pebble_round_2", 1.7, 20.0],
	[-0.35, 1.3, "pebble_round_4", 1.8, 75.0],
	[0.3, -1.3, "pebble_round_5", 1.8, 140.0],
	[-0.3, -3.9, "pebble_round_3", 1.7, 250.0],
]
# Cantiere: le due pietre delle rive (la prima e l'ultima) e sulla riva un mucchietto: x, z, quota, sasso, larghezza, gradi.
const FORD_HEAP := [
	[2.5, 4.2, 0.0, "pebble_square_1", 0.8, 10.0],
	[3.1, 4.4, 0.0, "pebble_square_3", 0.7, 80.0],
	[2.7, 4.7, 0.0, "pebble_round_1", 0.75, 200.0],
	[2.8, 4.4, 0.18, "pebble_square_2", 0.65, 130.0],
]
# Guado sul gradino diagonale (2026-11-28): oltre FORD_FILL_STRETCH la fila prende le pietre di mezzo (scarto x, sasso,
# larghezza, gradi), più piccole di quelle di base.
const FORD_FILL_STRETCH := 1.6
const FORD_FILL_STONES := [
	[0.3, "pebble_round_1", 1.5, 110.0],
	[-0.3, "pebble_round_4", 1.6, 200.0],
	[0.3, "pebble_round_2", 1.5, 320.0],
]
const FORD_PEBBLE_WIDTH := 1.1
const FORD_VERTICAL := 2.0
const FORD_SINK := 0.4
const FORD_HEAP_SINK := 0.05
static var _ford_meshes: Dictionary = {}

# Essiccatoio (SOURCES_PER_GIOCO/blender/scripts/drying_rack.py): un carico appeso per posto occupato, nell'ordine dei posti, alle
# x di SLOT_X della ricetta. Carne e pesce alla traversa alta, pelle alla bassa (punti in metri, assi di Godot: la y del
# Blender diventa -z). Ingrediente fresco e prodotto secco hanno lo stesso carico.
const RACK_TYPE := "drying_rack"
const RACK_ITEM_BY_RESOURCE := {
	"meat": "carne", "dried_meat": "carne",
	"fish_meat": "pesce", "dried_fish": "pesce",
	"hide": "pelle", "dried_hide": "pelle",
}
const RACK_SLOT_X := [-2.0, -1.2, -0.4, 0.4, 1.2, 2.0]  # graticcio stretto (2026-11-21)
# Ogni carico in tre misure secondo quanto è pieno il posto (2026-11-23): drying_rack_<carico>_1..3.glb (1, 2 o 3 pezzi);
# la misura la sceglie GameStateReader._sized_load. Un modello per posto, come prima.
const RACK_LOAD_LEVELS := 3
const RACK_TOP_HANG := Vector2(1.78, 0.0)     # (quota, z) traversa alta
const RACK_LOW_HANG := Vector2(1.05, -0.4225) # (quota, z) traversa bassa

# Affumicatoio (SOURCES_PER_GIOCO/blender/scripts/smokehouse.py, 2026-11-22): gli stessi carichi dell'essiccatoio, uno per
# posto occupato da carne, pesce o pelle (da affumicare o già affumicati), agli 8 punti SLOTS della ricetta: prima i 4
# della traversa davanti, poi i 4 di quella sotto la tettoia. Punti (x, quota, z) in metri, assi di Godot.
const SMOKEHOUSE_TYPE := "smokehouse"
const SMOKEHOUSE_ITEM_BY_RESOURCE := {
	"meat": "carne", "smoked_meat": "carne",
	"fish_meat": "pesce", "smoked_fish": "pesce",
	"hide": "pelle", "smoked_hide": "pelle",
}
const SMOKEHOUSE_SLOTS := [
	Vector3(-3.1, 1.85, -3.0), Vector3(-2.3, 1.85, -3.0), Vector3(1.3, 1.85, -3.0), Vector3(2.2, 1.85, -3.0),
	Vector3(-2.8, 1.698, 1.9), Vector3(-1.4, 1.698, 1.9), Vector3(0.0, 1.698, 1.9), Vector3(1.4, 1.698, 1.9),
]
# Catasta sul fianco: ceppi se c'è legna da ardere, fascine se ci sono bastoni (i due combustibili del gioco).
const SMOKEHOUSE_FUEL_PILES := {"firewood": "smokehouse_ceppi", "stick": "smokehouse_rametti"}
# Attrezzeria (SOURCES_PER_GIOCO/blender/scripts/toolmaker_hut.py, 2026-11-23): un modello per tipo di attrezzo pronto nei
# Prodotti finiti, già al suo posto attorno alla rastrelliera (o il travois sul fianco della capanna).
const TOOLMAKER_TYPE := "toolmaker_hut"
const TOOLMAKER_TOOL_BY_RESOURCE := {
	"stone_spear": "toolmaker_hut_lancia", "bow": "toolmaker_hut_arco", "arrow_bundle": "toolmaker_hut_frecce",
	"stone_axe": "toolmaker_hut_ascia", "bone_pick": "toolmaker_hut_piccone", "dried_hide_bag": "toolmaker_hut_borsa",
	"smoked_hide_bag": "toolmaker_hut_borsa_affumicata", "waterskin": "toolmaker_hut_otre", "travois": "toolmaker_hut_travois",
}
# Capanna degli attrezzi agricoli (farmer_hut.py, 2026-11-28): stesso meccanismo dell'attrezzeria. Bastone e falcetto
# alla parete est, mortaio e macina a terra davanti.
const FARMER_TOOL_BY_RESOURCE := {
	"digging_stick": "farmer_hut_bastone", "flint_sickle": "farmer_hut_falcetto",
	"grain_mortar": "farmer_hut_mortaio", "saddle_quern": "farmer_hut_macina",
}
# Pagliaio (haystack.py, 2026-11-28): un covone tondo per posto pieno, nell'ordine di HaystackShape.RACK_CENTERS.
const HAYSTACK_STACKS: Array[String] = ["haystack_paglia_1", "haystack_paglia_2", "haystack_paglia_3", "haystack_paglia_4"]
# Covoni del fieno (2026-12-09, haystack.py): stessa forma, verde-oliva; scelti per posto da GameStateReader._fuel_piles.
const HAYSTACK_HAY_STACKS: Array[String] = ["haystack_fieno_1", "haystack_fieno_2", "haystack_fieno_3", "haystack_fieno_4"]
# Covone a quarti (2026-12-08, richiesta utente: pagliaio da 4000, 1000 a covone): lo stesso modello schiacciato e
# stretto sulla sua base, "<modello>:<livello>" con livello 1-3 (HaystackShape.rack_level); pieno senza suffisso.
const PILE_LEVEL_SUFFIX := ":"
const PILE_LEVEL_HEIGHT: Array[float] = [0.0, 0.35, 0.6, 0.8, 1.0]
const PILE_LEVEL_WIDTH: Array[float] = [0.0, 0.75, 0.85, 0.95, 1.0]
# Edifici che mostrano gli attrezzi pronti nei Prodotti finiti: tipo -> risorsa -> modello.
const TOOL_SHOWCASES := {TOOLMAKER_TYPE: TOOLMAKER_TOOL_BY_RESOURCE, "farmer_hut": FARMER_TOOL_BY_RESOURCE}
# Edifici col focolare nel modello: centro del focolare (dalla ricetta, x e -y del Blender), in metri, assi di Godot.
# Lo accende Hearth3D senza le sue pietre (le ha il modello), con lo stato di tutti i focolari (GameStateReader.
# _hearth_state); MODEL_HEARTH_SCALES rimpicciolisce il fuoco dove le pietre del modello stanno più strette.
const MODEL_HEARTHS := {
	"smokehouse": Vector3(-0.4, 0.0, -1.6),     # smokehouse.py HEARTH_CENTER (-0,4, 1,6), anello 1,25 m
	"healer_hut": Vector3(-0.45, 0.0, -0.35),   # healer_hut.py HEARTH (-0,45, 0,35), anello 0,62 m: fuoco da infusi
	"potter_hut": Vector3(3.7, 0.0, 2.7),       # potter_hut.py PIT_CENTER (3,7, -2,7), fossa di cottura, anello 1,0 m
}
const MODEL_HEARTH_SCALES := {"healer_hut": 0.5, "potter_hut": 0.8}
# Spiazzo delle feste: il falò del banchetto è un focolare al centro del quadrato.
# Porta travois (2026-11-26): un travois appoggiato (travois_rack_travois, punta sulla traversa, gambe verso -Z del modello)
# per ognuno dei travois che ci sono ("travois_count" del 2D, 0-8), come nel 2D: prima i 4 posti di un lato (gambe verso
# la direzione dell'edificio), poi quelli dell'altro (girati di 180°). x dei posti in metri del modello (TravoisRackShape
# .TRAVOIS_X specchiate, come nella ricetta).
const TRAVOIS_RACK_TYPE := "travois_rack"
const TRAVOIS_RACK_MODEL := "travois_rack_travois"
const TRAVOIS_RACK_SLOT_X: Array[float] = [2.25, 0.75, -0.75, -2.25]

# Tettoia dell'acqua (2026-11-27): una giara (water_shelter_giara_piena / _vuota, la giara dei mucchi) per ogni valore di
# "jar_waters" del 2D (WaterJarService.shelter_jar_waters: l'acqua di ciascuna, > 0 = piena), fino a 10, nei posti del 2D
# (WaterShelterShape.JAR_ROWS, file 4 + 3 + 3) già specchiati come il modello (x = -x del 2D) e con z = y del 2D
# (retro a +z), in metri.
const WATER_SHELTER_TYPE := "water_shelter"
const WATER_SHELTER_JAR_FULL := "water_shelter_giara_piena"
const WATER_SHELTER_JAR_EMPTY := "water_shelter_giara_vuota"
const WATER_SHELTER_JAR_SLOTS: Array[Vector3] = [
	Vector3(2.4, 0.0, 2.6), Vector3(0.8, 0.0, 2.6), Vector3(-0.8, 0.0, 2.6), Vector3(-2.4, 0.0, 2.6),
	Vector3(1.6, 0.0, 1.2), Vector3(0.0, 0.0, 1.2), Vector3(-1.6, 0.0, 1.2),
	Vector3(1.6, 0.0, -0.2), Vector3(0.0, 0.0, -0.2), Vector3(-1.6, 0.0, -0.2),
]
# Tettoia delle gabbie (2026-11-27): un animale per ogni animale vero tenuto dentro (BuildingModelsSnapshot3D.kept_animals),
# uno per gabbia nell'ordine del 2D (CageShelterShape: 4 file da 5), tutti di una specie in un MultiMesh solo. Posti già
# specchiati come il modello (x = -x del 2D) e con z = -y del 2D (retro a +z), in metri. Modelli in render3d/assets/models/
# animals (SOURCES_PER_GIOCO/blender/scripts/kept_<specie>.py, muso verso +X); una specie senza modello non si disegna.
const CAGE_SHELTER_TYPE := "cage_shelter"
const KEPT_ANIMAL_MODELS := {
	"rabbit": "res://render3d/assets/models/animals/kept_rabbit.glb",
	"partridge": "res://render3d/assets/models/animals/kept_partridge.glb",
	# Domestici accucciati coi loro modelli (2026-11-28, scelta utente: distinti dal selvatico; galliformes.py e
	# kept_rabbit.py). Una specie domestica senza modello qui usa quello della selvatica d'origine (GameStateReader).
	"domestic_rabbit": "res://render3d/assets/models/animals/kept_domestic_rabbit.glb",
	"chicken": "res://render3d/assets/models/animals/kept_chicken.glb",
}
const CAGE_COLUMNS: Array[float] = [-3.0, -1.5, 0.0, 1.5, 3.0]
const CAGE_ROWS: Array[float] = [-3.3, -1.85, -0.4, 1.05]
const CAGE_FLOOR_Y := 0.04
# Movimento finto degli animali in gabbia (kept_animals.gdshader): tipo per specie (0 saltello, 1 becchettio).
const KEPT_ANIMAL_SHADER := preload("res://render3d/objects/animals/kept_animals.gdshader")
const KEPT_ANIMAL_MOTION := {"rabbit": 0.0, "partridge": 1.0, "domestic_rabbit": 0.0, "chicken": 1.0}
static var _kept_animal_materials: Dictionary = {}
const FEAST_GROUND_TYPE := "feast_ground"
const RUBBLE_TYPE := "rubble"

# Fossa dei rifiuti (SOURCES_PER_GIOCO/blender/scripts/waste_pit.py): lo strato di rifiuti sale dal fondo alla cima della parete
# e si allarga con lei secondo quanto è piena (BuildingModelsSnapshot3D.fills); piena del tutto = il cumulo stracolmo.
# Misure in metri come nella ricetta (FLOOR_Z, WALL_TOP_Z, FLOOR_RADIUS, WALL_TOP_RADIUS).
const PIT_FILL := "waste_pit_riempimento"
const PIT_FULL := "waste_pit_stracolma"
const PIT_FILL_RISE := 0.45 - 0.03
const PIT_FILL_WIDEN := 3.1 / 2.6 - 1.0

# Cartello dei cantieri non allestiti, per tutti i tipi (SOURCES_PER_GIOCO/blender/scripts/wip_sign.py).
const WIP_SIGN := "wip_sign"

# Cartelli dei lavori in attesa sugli edifici (2026-12-05, SOURCES_PER_GIOCO/blender/scripts/job_signs.py): verde con la
# freccia = in miglioramento, rosso con la X = da demolire (BuildingModelsSnapshot3D.job_signs). Come nel 2D
# (MicroCellRenderer._draw_job_markers) spostati verso l'angolo dell'edificio (JOB_MARKER_OFFSET, da pixel a microcelle).
const JOB_SIGN_NONE := 0
const JOB_SIGN_UPGRADE := 1
const JOB_SIGN_DEMOLISH := 2
const JOB_SIGN_MODELS := {JOB_SIGN_UPGRADE: "job_sign_upgrade", JOB_SIGN_DEMOLISH: "job_sign_demolish"}

# Niente LOD per gli edifici (2026-11-20, richiesta utente): con la soglia LOD della vista 3D (UserOptions.quality_3d_lod_threshold,
# 16 px) la semplificazione automatica dell'import cancellava da lontano i pezzi piccoli e staccati (sassi e bastoncini
# delle pietre rituali). Gli edifici sono pochi: si tiene sempre il modello pieno, con una lod_bias altissima su ogni
# MeshInstance3D (anche cartello, riempimento della fossa e carichi dell'essiccatoio).
const NO_LOD_BIAS := 1000.0


static func has_models(type_name: String) -> bool:
	return MODELS.has(type_name)


# base_global: angolo della cella in microcelle assolute (per l'altezza del terreno). stream_mask: maschera del ruscello
# della cella (StreamMask3D, per la quota del guado; null = niente ruscello). null se non c'è niente da disegnare.
static func build(snapshot: BuildingModelsSnapshot3D, base_global: Vector2, stream_mask: Image = null) -> Node3D:
	if snapshot.size() == 0:
		return null
	var root := Node3D.new()
	var earthwork_masks := _earthwork_masks(snapshot)
	for i in range(snapshot.size()):
		var center := snapshot.centers[i]
		var y := GroundHeight3D.land_height(base_global.x + center.x, base_global.y + center.y)
		var position := Vector3(center.x, y, center.y)
		# Cartello "cantiere" su ogni edificio piazzato e non ancora allestito (come nel 2D), sempre girato verso sud
		# (la camera guarda da lì); giallo su tutte e due le facce.
		if snapshot.stages[i] == BuildingConstructionStage.NOT_SET_UP:
			var sign_mesh := _load_mesh(WIP_SIGN)
			if sign_mesh != null:
				var sign_instance := MeshInstance3D.new()
				sign_instance.mesh = sign_mesh
				sign_instance.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * MODEL_SCALE), position)
				root.add_child(sign_instance)
		var job_sign := snapshot.job_signs[i] if i < snapshot.job_signs.size() else JOB_SIGN_NONE
		if JOB_SIGN_MODELS.has(job_sign):
			var job_mesh := _load_mesh(String(JOB_SIGN_MODELS[job_sign]))
			if job_mesh != null:
				var offset := MicroCellRenderer.JOB_MARKER_OFFSET / float(MicroCellRenderer.CELL_SIZE)
				var sign_x := center.x + offset.x
				var sign_z := center.y + offset.y
				var job_instance := MeshInstance3D.new()
				job_instance.mesh = job_mesh
				job_instance.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * MODEL_SCALE),
						Vector3(sign_x, GroundHeight3D.land_height(base_global.x + sign_x, base_global.y + sign_z), sign_z))
				root.add_child(job_instance)
		if i < snapshot.site_debris.size() and snapshot.site_debris[i]:
			_add_site_debris(root, position, snapshot.ids[i])
		var linear_mask := snapshot.linear_masks[i] if i < snapshot.linear_masks.size() else 0
		var mesh := _mesh_for(snapshot.type_names[i], snapshot.stages[i], linear_mask, snapshot.doors[i])
		if mesh == null:
			continue
		# Angoli di vallo e palizzata (stesso argine): cumuli solo dove la diagonale non continua.
		var wall_type := snapshot.type_names[i]
		if (wall_type == EARTHWORK_TYPE or wall_type == PALISADE_TYPE) and EARTHWORK_CORNER_TURNS.has(linear_mask):
			var wall_stage := snapshot.stages[i]
			var wall_finished := wall_stage == BuildingConstructionStage.COMPLETE 				or wall_stage == (MODELS[wall_type] as Array).size() - 1
			var domes := _earthwork_corner_domes(Vector2i(center.floor()), linear_mask, earthwork_masks)
			if wall_type == EARTHWORK_TYPE:
				mesh = _earthwork_mesh(linear_mask, wall_finished, domes)
			else:
				mesh = _palisade_mesh(linear_mask, wall_finished, snapshot.doors[i], domes)
		# Campo (2026-11-28): la forma vera, appezzamenti compresi.
		if snapshot.type_names[i] == FIELD_TYPE and i < snapshot.field_cells.size():
			var field_stage := snapshot.stages[i]
			var field_finished := field_stage == BuildingConstructionStage.COMPLETE \
				or field_stage == (MODELS[FIELD_TYPE] as Array).size() - 1
			mesh = _field_mesh(snapshot.field_cells[i], field_finished)
		# Prato da foraggio (2026-12-02): la forma vera con l'erba di ogni lotto.
		if snapshot.type_names[i] == MEADOW_TYPE and i < snapshot.field_cells.size():
			var meadow_stage := snapshot.stages[i]
			var meadow_finished := meadow_stage == BuildingConstructionStage.COMPLETE \
				or meadow_stage == (MODELS[MEADOW_TYPE] as Array).size() - 1
			var lot_stages: Dictionary = snapshot.meadow_stages[i] if i < snapshot.meadow_stages.size() else {}
			mesh = _meadow_mesh(snapshot.field_cells[i], lot_stages, meadow_finished, maxi(meadow_stage, 1))
		var door := snapshot.doors[i]
		# Guado (2026-11-26): centro, verso e lunghezza dal ruscello disegnato (ford_fit), non dalla microcella.
		if snapshot.type_names[i] == FORD_TYPE:
			# Sul gradino diagonale (2026-11-28): la fila decisa dal gioco sulle due microcelle (ford_span_fit).
			var ford_span: PackedVector2Array = snapshot.ford_spans[i] if i < snapshot.ford_spans.size() else PackedVector2Array()
			var fit := ford_span_fit(ford_span, stream_mask) if ford_span.size() == 2 else ford_fit(stream_mask, center, door)
			var fitted_center: Vector2 = fit["center"]
			door = fit["door"]
			var ford_stage := snapshot.stages[i]
			var ford_last := (MODELS[FORD_TYPE] as Array).size() - 1
			mesh = ford_mesh(ford_stage == BuildingConstructionStage.COMPLETE or ford_stage == ford_last, fit["stretch"], ford_span.size() == 2)
			position = Vector3(fitted_center.x, _ford_ground(base_global, fitted_center, stream_mask), fitted_center.y)
		# Sbarramento sul ruscello (2026-12-13): alla quota del letto, come il guado.
		if snapshot.type_names[i] == STREAM_BARRIER_TYPE:
			position.y = _ford_ground(base_global, center, stream_mask)
		if snapshot.type_names[i] == GATE_TYPE:
			door = GateShape.open_side(linear_mask, door)
			var gate_stage := snapshot.stages[i]
			var gate_finished := gate_stage == BuildingConstructionStage.COMPLETE or gate_stage == (MODELS[GATE_TYPE] as Array).size() - 1
			if gate_finished and i < snapshot.gate_open.size() and not snapshot.gate_open[i]:
				mesh = _load_mesh(GATE_CLOSED)
		# Vallo, palizzata e sentiero: i pezzi sono già girati per lato, il modello resta col nord a -Z.
		if is_composed_linear(snapshot.type_names[i]):
			door = Vector2(0.0, -1.0)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		var basis := Basis.looking_at(Vector3(door.x, 0.0, door.y), Vector3.UP).scaled(Vector3.ONE * MODEL_SCALE)
		instance.transform = Transform3D(basis, position)
		instance.set_meta("building_id", snapshot.ids[i])
		# Vallo e palizzata piegati sul terreno come il sentiero (2026-12-05): appoggiati rigidi alla quota del centro, due
		# pezzi vicini restavano a quote un filo diverse e sul bordo si apriva una fessura (la righetta chiara a ogni
		# giunzione). Annerito dall'incendio: il materiale piegato prende il posto di quello scurito, come sul sentiero.
		if snapshot.type_names[i] == PATH_TYPE or snapshot.type_names[i] == EARTHWORK_TYPE \
				or snapshot.type_names[i] == PALISADE_TYPE:
			_drape_path(instance, base_global, center, position.y)
		# Prato e campo piegati sul terreno (campo: 2026-12-08, richiesta utente: su un pendio metà campo restava sotto terra).
		if snapshot.type_names[i] == MEADOW_TYPE or snapshot.type_names[i] == FIELD_TYPE:
			_drape_meadow(instance, base_global, center, position.y)
		root.add_child(instance)
		if i < snapshot.scorch.size() and snapshot.scorch[i] > 0.0:
			_apply_scorch(instance, snapshot.scorch[i])
		if i < snapshot.fills.size() and snapshot.fills[i] > 0.0:
			_add_pit_fill(instance, snapshot.fills[i])
		if i < snapshot.rack_loads.size() and not snapshot.rack_loads[i].is_empty():
			_add_rack_loads(instance, snapshot.rack_loads[i], snapshot.type_names[i])
		if i < snapshot.fuel_piles.size() and not snapshot.fuel_piles[i].is_empty():
			_add_fuel_piles(instance, snapshot.fuel_piles[i])
		if i < snapshot.travois_counts.size() and snapshot.travois_counts[i] > 0:
			_add_rack_travois(instance, snapshot.travois_counts[i])
		if i < snapshot.jar_waters.size() and not (snapshot.jar_waters[i] as Array).is_empty():
			_add_shelter_jars(instance, snapshot.jar_waters[i])
		if i < snapshot.kept_animals.size() and not (snapshot.kept_animals[i] as PackedStringArray).is_empty():
			_add_caged_animals(instance, snapshot.kept_animals[i])
		if i < snapshot.heated.size() and snapshot.heated[i] and HEATED_SMOKE_TOP.has(snapshot.type_names[i]):
			var baking := BAKING_SMOKE_TYPES.has(snapshot.type_names[i])
			var smoke := HearthFire3D.smoke_particles(BAKING_SMOKE_AMOUNT if baking else HEATED_SMOKE_AMOUNT,
				BAKING_SMOKE_OPACITY if baking else HEATED_SMOKE_OPACITY, HEATED_SMOKE_VELOCITY, HEATED_SMOKE_SIZE)
			smoke.position = position + Vector3(0.0, float(HEATED_SMOKE_TOP[snapshot.type_names[i]]), 0.0)
			root.add_child(smoke)
	_add_ford_link_arms(root, snapshot.ford_links, base_global, stream_mask)
	if root.get_child_count() == 0:
		root.free()
		return null
	_disable_lod(root)
	return root


# Ciottoli del raccordo tra sentiero e guado (2026-11-29, richiesta utente: "gli stessi ciottolini del sentiero"): sulla
# microcella del guado, dal lato di ogni pezzo di sentiero che la tocca (GameStateReader.ford_links: [bordo, verso la fila]),
# un pezzo di sentiero con un solo vicino (_path_mesh: centro + braccio verso il sentiero) piegato sul terreno come i
# pezzi di sentiero (path_drape), con le quote d'angolo del terreno 3D (letto del ruscello compreso, come TerrainMesh3D),
# così segue la riva che scende. Dove l'acqua comincia prima del centro, gli ultimi ciottoli stanno sul fondo.


static func _add_ford_link_arms(root: Node3D, links: PackedVector2Array, base_global: Vector2, stream_mask: Image) -> void:
	for i in range(0, links.size() - 1, 2):
		var edge := links[i]
		var toward := links[i + 1]
		var cell := Vector2i(-1, -1)
		var step := Vector2i.ZERO
		if is_equal_approx(edge.x, roundf(edge.x)):
			step = Vector2i(-1, 0) if toward.x > edge.x else Vector2i(1, 0)
			cell = Vector2i(int(roundf(edge.x)) - (0 if toward.x > edge.x else 1), int(floor(edge.y)))
		else:
			step = Vector2i(0, -1) if toward.y > edge.y else Vector2i(0, 1)
			cell = Vector2i(int(floor(edge.x)), int(roundf(edge.y)) - (0 if toward.y > edge.y else 1))
		var side := LinearShape.SIDE_DIRECTIONS.find(Vector2(step))
		if side < 0:
			continue
		var corners := Vector4.ZERO
		var k := 0
		for corner in [Vector2i(cell.x, cell.y), Vector2i(cell.x + 1, cell.y), Vector2i(cell.x, cell.y + 1), Vector2i(cell.x + 1, cell.y + 1)]:
			var h := GroundHeight3D.land_height(base_global.x + corner.x, base_global.y + corner.y)
			if stream_mask != null:
				h -= StreamMask3D.bed_depth_at(stream_mask, corner.x, corner.y)
			corners[k] = h
			k += 1
		var center_height := (corners.x + corners.y + corners.z + corners.w) / 4.0
		var instance := MeshInstance3D.new()
		# Pezzo centrale più il braccio verso il sentiero, come un pezzo di sentiero a un vicino (2026-11-29: col solo
		# braccio il centro della microcella restava senza ciottoli).
		instance.mesh = _path_mesh(1 << side)
		var center := Vector2(cell) + Vector2(0.5, 0.5)
		instance.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * MODEL_SCALE), Vector3(center.x, center_height, center.y))
		_apply_path_drape(instance, corners - Vector4.ONE * center_height)
		root.add_child(instance)


static func _stream_water_at(stream_mask: Image, point: Vector2) -> float:
	var ppm := StreamMask3D.PIXELS_PER_MICROCELL
	var size := stream_mask.get_width()
	var px := clampi(int(floor(point.x * ppm)), 0, size - 1)
	var py := clampi(int(floor(point.y * ppm)), 0, size - 1)
	return stream_mask.get_pixel(px, py).r


# Sentiero piegato sul terreno (2026-11-28, richiesta utente: i pezzi non si univano, i ciottoli affondavano dove il
# terreno sale): lo shader path_drape alza o abbassa ogni vertice con le quattro quote d'angolo della microcella, quelle
# del terreno 3D, meno la quota del centro a cui il pezzo è appoggiato. Niente calcolo per vertice qui.
const PATH_DRAPE_SHADER := preload("res://render3d/objects/buildings/path_drape.gdshader")
static var _path_drape_material: ShaderMaterial


static func _drape_path(instance: MeshInstance3D, base_global: Vector2, center: Vector2, center_height: float) -> void:
	var i := floorf(center.x)
	var j := floorf(center.y)
	var heights := Vector4(
		GroundHeight3D.land_height(base_global.x + i, base_global.y + j),
		GroundHeight3D.land_height(base_global.x + i + 1.0, base_global.y + j),
		GroundHeight3D.land_height(base_global.x + i, base_global.y + j + 1.0),
		GroundHeight3D.land_height(base_global.x + i + 1.0, base_global.y + j + 1.0))
	_apply_path_drape(instance, heights - Vector4.ONE * center_height)


# Prato da foraggio piegato sul terreno (2026-12-08, vedi meadow_drape.gdshader): le quote di tutti gli angoli di
# microcella sotto il prato (più uno di margine), meno quella del centro, in una texture piccola; un materiale per prato.
const MEADOW_DRAPE_SHADER := preload("res://render3d/objects/buildings/meadow_drape.gdshader")


static func _drape_meadow(instance: MeshInstance3D, base_global: Vector2, center: Vector2, center_height: float) -> void:
	if instance.mesh == null:
		return
	var aabb := instance.mesh.get_aabb()
	var basis := instance.transform.basis
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for k in range(8):
		var corner := basis * aabb.get_endpoint(k)
		low = Vector2(minf(low.x, corner.x), minf(low.y, corner.z))
		high = Vector2(maxf(high.x, corner.x), maxf(high.y, corner.z))
	var origin := Vector2i(floori(center.x + low.x) - 1, floori(center.y + low.y) - 1)
	var size := Vector2i(ceili(center.x + high.x) + 2, ceili(center.y + high.y) + 2) - origin
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RF)
	for y in range(size.y):
		for x in range(size.x):
			var h := GroundHeight3D.land_height(base_global.x + origin.x + x, base_global.y + origin.y + y)
			image.set_pixel(x, y, Color(h - center_height, 0.0, 0.0))
	var material := ShaderMaterial.new()
	material.shader = MEADOW_DRAPE_SHADER
	material.set_shader_parameter("corner_heights", ImageTexture.create_from_image(image))
	material.set_shader_parameter("grid_offset", center - Vector2(origin))
	material.set_shader_parameter("model_scale", MODEL_SCALE)
	instance.material_override = material


# Quote d'angolo (NO, NE, SO, SE) già meno quella del centro dell'istanza.
static func _apply_path_drape(instance: MeshInstance3D, corner_offsets: Vector4) -> void:
	if _path_drape_material == null:
		_path_drape_material = ShaderMaterial.new()
		_path_drape_material.shader = PATH_DRAPE_SHADER
		_path_drape_material.set_shader_parameter("model_scale", MODEL_SCALE)
	instance.material_override = _path_drape_material
	instance.set_instance_shader_parameter("corner_heights", corner_offsets)


# Annerito (2026-11-28, incendio passo 5): i materiali del modello rifatti più scuri (non material_overlay, che è del
# contorno di selezione, Outline3D). Un materiale scuro per materiale e gradino, tenuto da parte.
const SCORCH_DARKEN: float = 0.75
const SCORCH_STEPS: int = 10
static var _scorched_materials: Dictionary = {}


static func scorch_step(scorch: float) -> int:
	return ceili(clampf(scorch, 0.0, 1.0) * float(SCORCH_STEPS))


static func _apply_scorch(instance: MeshInstance3D, scorch: float) -> void:
	var step := scorch_step(scorch)
	if step <= 0 or instance.mesh == null:
		return
	var factor := 1.0 - SCORCH_DARKEN * float(step) / float(SCORCH_STEPS)
	for surface in range(instance.mesh.get_surface_count()):
		var material := instance.mesh.surface_get_material(surface) as BaseMaterial3D
		if material == null:
			continue
		var key := "%d:%d" % [material.get_instance_id(), step]
		var dark: BaseMaterial3D = _scorched_materials.get(key)
		if dark == null:
			dark = material.duplicate() as BaseMaterial3D
			var base := material.albedo_color
			dark.albedo_color = Color(base.r * factor, base.g * factor, base.b * factor, base.a)
			_scorched_materials[key] = dark
		instance.set_surface_override_material(surface, dark)


static func _disable_lod(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).lod_bias = NO_LOD_BIAS
	for child in node.get_children():
		_disable_lod(child)


# Riempimento della fossa, figlio del suo modello (stessa scala e rotazione, misure in metri del modello).
static func _add_pit_fill(pit: MeshInstance3D, fill: float) -> void:
	var full := fill >= 1.0
	var mesh := _load_mesh(PIT_FULL if full else PIT_FILL)
	if mesh == null:
		return
	var layer := MeshInstance3D.new()
	layer.mesh = mesh
	if not full:
		var widen := 1.0 + PIT_FILL_WIDEN * fill
		layer.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(widen, 1.0, widen)), Vector3(0.0, PIT_FILL_RISE * fill, 0.0))
	pit.add_child(layer)


# Carichi appesi all'essiccatoio o all'affumicatoio, figli del suo modello (stessa scala e rotazione, misure in metri del
# modello). Gli stessi modelli per tutti e due.
static func _add_rack_loads(rack: MeshInstance3D, loads: PackedStringArray, type_name: String) -> void:
	var smokehouse := type_name == SMOKEHOUSE_TYPE
	var slot_count := SMOKEHOUSE_SLOTS.size() if smokehouse else RACK_SLOT_X.size()
	for slot in range(mini(loads.size(), slot_count)):
		var item := loads[slot]
		if item.is_empty():
			continue
		var mesh := _load_mesh("drying_rack_" + item)
		if mesh == null:
			continue
		var load_instance := MeshInstance3D.new()
		load_instance.mesh = mesh
		if smokehouse:
			load_instance.position = SMOKEHOUSE_SLOTS[slot]
		else:
			var hang: Vector2 = RACK_LOW_HANG if item.begins_with("pelle") else RACK_TOP_HANG
			load_instance.position = Vector3(RACK_SLOT_X[slot], hang.x, hang.y)
		rack.add_child(load_instance)


# Macerie sopra un cantiere coi detriti dei ceppi, al centro dell'edificio come nel 2D (non girate: il mucchio è tondo).
static func _add_site_debris(root: Node3D, position: Vector3, building_id: int) -> void:
	var mesh := _load_mesh(RUBBLE_TYPE)
	if mesh == null:
		return
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * MODEL_SCALE), position)
	instance.set_meta("building_id", building_id)
	root.add_child(instance)


# Catasta dell'affumicatoio (ceppi, fascine) o attrezzi pronti dell'attrezzeria, figli del modello: già al loro posto.
static func _add_fuel_piles(building: MeshInstance3D, piles: PackedStringArray) -> void:
	for pile_name in piles:
		var parts := pile_name.split(PILE_LEVEL_SUFFIX)
		var level := clampi(int(parts[1]), 1, PILE_LEVEL_HEIGHT.size() - 1) if parts.size() > 1 else 0
		var mesh := _load_mesh(parts[0])
		if mesh == null:
			continue
		var pile := MeshInstance3D.new()
		pile.mesh = mesh
		if level > 0:
			# Schiacciato attorno al centro della sua base, così resta al suo posto e appoggiato.
			var box := mesh.get_aabb()
			var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
			var squash := Basis.IDENTITY.scaled(Vector3(PILE_LEVEL_WIDTH[level], PILE_LEVEL_HEIGHT[level], PILE_LEVEL_WIDTH[level]))
			pile.transform = Transform3D(squash, base - squash * base)
		building.add_child(pile)


# Travois appoggiati al porta travois, figli del suo modello (stessa scala e rotazione, misure in metri del modello).
static func _add_rack_travois(rack: MeshInstance3D, count: int) -> void:
	var mesh := _load_mesh(TRAVOIS_RACK_MODEL)
	if mesh == null:
		return
	var per_side := TRAVOIS_RACK_SLOT_X.size()
	for k in range(mini(count, per_side * 2)):
		var travois := MeshInstance3D.new()
		travois.mesh = mesh
		var turn := 0.0 if k < per_side else PI
		travois.transform = Transform3D(Basis(Vector3.UP, turn), Vector3(TRAVOIS_RACK_SLOT_X[k % per_side], 0.0, 0.0))
		rack.add_child(travois)


# Giare sotto la tettoia dell'acqua (WATER_SHELTER_JAR_SLOTS), piene o vuote come nel 2D, ognuna girata un poco a caso
# (sempre la stessa per posto).
static func _add_shelter_jars(shelter: MeshInstance3D, waters: Array) -> void:
	var full := _load_mesh(WATER_SHELTER_JAR_FULL)
	var empty := _load_mesh(WATER_SHELTER_JAR_EMPTY)
	for k in range(mini(waters.size(), WATER_SHELTER_JAR_SLOTS.size())):
		var mesh := full if int(waters[k]) > 0 else empty
		if mesh == null:
			continue
		var jar := MeshInstance3D.new()
		jar.mesh = mesh
		jar.transform = Transform3D(Basis(Vector3.UP, float(k) * 0.9), WATER_SHELTER_JAR_SLOTS[k])
		shelter.add_child(jar)


# Animali nelle gabbie della tettoia: il k-esimo animale nella k-esima gabbia (CAGE_ROWS x CAGE_COLUMNS), girato un poco
# a caso ma fisso per gabbia; un MultiMesh per specie, figlio dell'edificio (ne prende posizione, rotazione e scala).
static func _add_caged_animals(shelter: MeshInstance3D, species: PackedStringArray) -> void:
	var by_species := {}
	for k in range(mini(species.size(), CAGE_ROWS.size() * CAGE_COLUMNS.size())):
		if not KEPT_ANIMAL_MODELS.has(species[k]):
			continue
		var x := -CAGE_COLUMNS[k % CAGE_COLUMNS.size()]
		var z := -CAGE_ROWS[k / CAGE_COLUMNS.size()]
		if not by_species.has(species[k]):
			by_species[species[k]] = []
		(by_species[species[k]] as Array).append(Transform3D(Basis(Vector3.UP, float(k) * 1.3), Vector3(x, CAGE_FLOOR_Y, z)))
		(by_species[species[k]] as Array).append(k)
	for name in by_species:
		var mesh := ModelMesh3D.load_mesh(KEPT_ANIMAL_MODELS[name])
		if mesh == null:
			continue
		# coppie (trasformazione, gabbia): la gabbia dà il seme del movimento, fisso per gabbia
		var placed: Array = by_species[name]
		var count := placed.size() / 2
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = mesh
		multimesh.instance_count = count
		for j in range(count):
			multimesh.set_instance_transform(j, placed[j * 2])
			var motion_seed := float(posmod(hash(int(placed[j * 2 + 1]) * 7919 + 13), 1000)) / 1000.0
			multimesh.set_instance_custom_data(j, Color(motion_seed, float(KEPT_ANIMAL_MOTION.get(name, 0.0)), 0.0, 0.0))
		var animals := MultiMeshInstance3D.new()
		animals.name = "Kept_" + String(name)
		animals.multimesh = multimesh
		animals.material_override = _kept_animal_material(mesh)
		shelter.add_child(animals)


# Materiale col movimento finto, uno per modello: i colori dei vertici letti come li legge il materiale importato.
static func _kept_animal_material(mesh: Mesh) -> ShaderMaterial:
	if _kept_animal_materials.has(mesh):
		return _kept_animal_materials[mesh]
	var material := ShaderMaterial.new()
	material.shader = KEPT_ANIMAL_SHADER
	var imported := mesh.surface_get_material(0) as BaseMaterial3D if mesh.get_surface_count() > 0 else null
	material.set_shader_parameter("srgb_colors", imported == null or imported.vertex_color_is_srgb)
	_kept_animal_materials[mesh] = material
	return material


# Dove sta il focolare del modello (MODEL_HEARTHS) rispetto al centro dell'edificio, in microcelle (x = est, y = sud),
# con la porta verso `door` (stessa rotazione del modello in build()).
static func model_hearth_offset(type_name: String, door: Vector2) -> Vector2:
	var basis := Basis.looking_at(Vector3(door.x, 0.0, door.y), Vector3.UP)
	var offset := basis * (MODEL_HEARTHS[type_name] as Vector3) * MODEL_SCALE
	return Vector2(offset.x, offset.z)


# Modello dell'edificio finito (anteprima del piazzamento, PlacementGhost3D); null se il tipo non ha modelli.
# linear_mask: vicini del pezzo per gli edifici lineari (il vallo), come nel 2D; outward: direzione dell'edificio (2D,
# TentShapes.direction_vector), per la parte dei pali della palizzata.
static func finished_mesh(type_name: String, linear_mask: int = 0, outward: Vector2 = Vector2(0, 1)) -> Mesh:
	return _mesh_for(type_name, BuildingConstructionStage.COMPLETE, linear_mask, outward)


static func _mesh_for(type_name: String, stage: int, linear_mask: int = 0, outward: Vector2 = Vector2(0, 1)) -> Mesh:
	var names: Array = MODELS.get(type_name, [])
	if names.is_empty():
		return null
	var index := names.size() - 1 if stage == BuildingConstructionStage.COMPLETE else stage
	if index < 0 or index >= names.size():
		return null
	if String(names[index]).is_empty():
		return null
	if type_name == FORD_TYPE:
		return ford_mesh(index == names.size() - 1)
	if type_name == EARTHWORK_TYPE:
		return _earthwork_mesh(linear_mask, index == names.size() - 1)
	if type_name == PATH_TYPE:
		return _path_mesh(linear_mask) if index == names.size() - 1 else _load_mesh(PATH_CANTIERE)
	if type_name == PALISADE_TYPE:
		return _palisade_mesh(linear_mask, index == names.size() - 1, outward)
	if type_name == STREAM_BARRIER_TYPE:
		return _stream_barrier_mesh(linear_mask, index == names.size() - 1)
	if type_name == FIELD_TYPE:
		return _field_mesh(FieldShape.base_cells(), index == names.size() - 1)
	if type_name == MEADOW_TYPE:
		return _meadow_mesh(FieldShape.base_cells(MEADOW_BASE_SIZE), {}, index == names.size() - 1, index)
	return _load_mesh(names[index])


# Forma del campo per le sue celle NON ruotate (FieldShape.base_cells_of: (0,0) = capanno, il 3x3 centrato sull'origine)
# e la fase (vedi FIELD_TYPE). Una forma per combinazione, fatta una volta. In metri del modello, assi di Godot: la x del
# 2D va a -X e la y a -Z, come le ricette (il nord del 2D a +Z, girato poi con la porta come ogni edificio).
static func _field_mesh(cells: Array, finished: bool) -> Mesh:
	var sorted_cells: Array[Vector2i] = []
	sorted_cells.assign(cells if not cells.is_empty() else FieldShape.base_cells())
	sorted_cells.sort()
	var key := [sorted_cells, finished]
	if _field_meshes.has(key):
		return _field_meshes[key]
	var lookup := {}
	for cell in sorted_cells:
		lookup[cell] = true
	var middle := Vector2(FieldShape.BASE_SIZE / 2)
	var placed: Array = []
	var stakes := {}
	for cell in sorted_cells:
		var offset := (Vector2(cell) - middle) * FIELD_CELL_METERS
		var origin := Vector3(-offset.x, 0.0, -offset.y)
		var piece: String
		if cell == FieldShape.SHED_CELL:
			piece = FIELD_SHED[1 if finished else 0]
		else:
			piece = FIELD_SOIL if finished else FIELD_SOIL_FLAT
		placed.append([_load_mesh(piece), Transform3D(Basis.IDENTITY, origin)])
		if not finished:
			continue
		for side in range(FIELD_SIDES.size()):
			if lookup.has(cell + FIELD_SIDES[side]):
				continue
			var fence := FIELD_FENCE_GATE if cell == FieldShape.GATE_CELL and side == 0 else FIELD_FENCE
			placed.append([_load_mesh(fence), Transform3D(_quarter_turns(side).basis, origin)])
			# Paletti ai capi del tratto: (±metà, -metà + rientro) del lato nord, girati per lato come il pezzo.
			for end in [-1.0, 1.0]:
				var tip := Vector2(end * FIELD_CELL_METERS * 0.5, -FIELD_CELL_METERS * 0.5 + FIELD_FENCE_INSET)
				for turn in range(side):
					tip = Vector2(-tip.y, tip.x)
				var at := offset + tip
				stakes[Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))] = at
	for at: Vector2 in stakes.values():
		placed.append([_load_mesh(FIELD_STAKE), Transform3D(Basis.IDENTITY, Vector3(-at.x, 0.0, -at.y))])
	var result := _merge_meshes(placed)
	_field_meshes[key] = result
	return result


# Forma del prato da foraggio (vedi MEADOW_TYPE): celle NON ruotate ((0,0) = capanno, il 5x5 da (0,0) a (4,4)), stadio di
# ogni lotto (cella -> 0/1/2, GameStateReader.meadow_stage; senza voce = rasa) e fase. Una forma per combinazione: capanno
# e recinto dai .glb, il tappeto da _meadow_patch (un pezzo per lotto, rifatto solo se cambia il suo vicinato).
static func _meadow_mesh(cells: Array, stages: Dictionary, finished: bool, site_stage: int = 1) -> Mesh:
	var sorted_cells: Array[Vector2i] = []
	sorted_cells.assign(cells if not cells.is_empty() else FieldShape.base_cells(MEADOW_BASE_SIZE))
	sorted_cells.sort()
	# Tipo di tappeto per lotto (il capanno non ne ha). Cantiere: i primi lotti (per colonne, dal capanno) arati, un terzo
	# nella prima fase e due terzi nella seconda; gli altri senza tappeto (terreno normale, come il campo in cantiere).
	var kinds := {}
	var lawn_index := 0
	var lawn_count := sorted_cells.size() - (1 if sorted_cells.has(FieldShape.SHED_CELL) else 0)
	for cell in sorted_cells:
		if cell == FieldShape.SHED_CELL:
			continue
		if finished:
			var look := int(stages.get(cell, CultivationService.MeadowLook.MOWN))
			kinds[cell] = MeadowKind.WINTER if look == CultivationService.MeadowLook.WINTER else clampi(look, MeadowKind.STUBBLE, MeadowKind.HAY)
		else:
			if lawn_index < (lawn_count * clampi(site_stage, 1, 2) + 2) / 3:
				kinds[cell] = MeadowKind.TILLED
		lawn_index += 1
	var key := [sorted_cells, kinds.values(), finished]
	if _field_meshes.has(key):
		return _field_meshes[key]
	var lookup := {}
	for cell in sorted_cells:
		lookup[cell] = true
	var middle := Vector2(MEADOW_BASE_SIZE / 2)
	var placed: Array = []
	for cell in sorted_cells:
		var offset := (Vector2(cell) - middle) * FIELD_CELL_METERS
		var origin := Vector3(-offset.x, 0.0, -offset.y)
		if cell == FieldShape.SHED_CELL:
			placed.append([_load_mesh(MEADOW_SHED[1 if finished else 0]), Transform3D(Basis.IDENTITY, origin)])
		if not finished:
			continue
		for side in range(FIELD_SIDES.size()):
			if not lookup.has(cell + FIELD_SIDES[side]):
				placed.append([_load_mesh(MEADOW_FENCE), Transform3D(_quarter_turns(side).basis, origin)])
	var result := _merge_meshes(placed)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	if _meadow_patches.size() > MEADOW_PATCH_CACHE_MAX:
		_meadow_patches.clear()
	for cell: Vector2i in kinds:
		var around: Array[int] = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				around.append(int(kinds.get(cell + Vector2i(dx, dy), -1)))
		var patch_key := [cell, around]
		if not _meadow_patches.has(patch_key):
			_meadow_patches[patch_key] = _meadow_patch(cell, around, middle)
		var patch: Array = _meadow_patches[patch_key]
		vertices.append_array(patch[0])
		normals.append_array(patch[1])
		colors.append_array(patch[2])
	if not vertices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if _meadow_material == null:
			_meadow_material = FlatMeshBuilder.vertex_color_linear_material()
		result.surface_set_material(result.get_surface_count() - 1, _meadow_material)
	_field_meshes[key] = result
	return result


# Pezzo di tappeto di un lotto: [vertici, normali, colori]. around = tipi dei 3x3 lotti attorno (riga per riga da nord-
# ovest, -1 = fuori dal prato o capanno). Tutto ciò che sta sul confine fra due lotti dipende solo dal punto e dai lotti che
# lo toccano, così i pezzi vicini combaciano senza crepe né stacchi di colore. Assi come _meadow_mesh (x del 2D a -X).
static func _meadow_patch(cell: Vector2i, around: Array[int], middle: Vector2) -> Array:
	var builder := FlatMeshBuilder.new()
	var center := (Vector2(cell) - middle) * FIELD_CELL_METERS
	var half := FIELD_CELL_METERS * 0.5
	var step := FIELD_CELL_METERS / float(MEADOW_GRID)
	# Lotti non a prato vicini (fuori o capanno): centri, per la discesa a terra.
	var walls: Array[Vector2] = []
	for k in range(9):
		if around[k] < 0:
			walls.append(center + Vector2(float(k % 3 - 1), float(k / 3 - 1)) * FIELD_CELL_METERS)
	var points: Array[Vector3] = []
	var tints: Array[Color] = []
	for j in range(MEADOW_GRID + 1):
		for i in range(MEADOW_GRID + 1):
			var p := center + Vector2(-half + i * step, -half + j * step)
			var sample := _meadow_sample(p, cell, around, center, walls)
			var h: float = sample[0]
			# Interno mosso (bordi fissi: li condivide il lotto vicino).
			if i > 0 and j > 0 and i < MEADOW_GRID and j < MEADOW_GRID:
				h *= lerpf(0.9, 1.08, float(posmod(hash(Vector3i(cell.x, cell.y, j * 97 + i)), 1000)) / 1000.0)
			points.append(Vector3(-p.x, 0.03 + h, -p.y))
			tints.append(sample[1])
	var row := MEADOW_GRID + 1
	for j in range(MEADOW_GRID):
		for i in range(MEADOW_GRID):
			var a := j * row + i
			var tint: Color = (tints[a] + tints[a + 1] + tints[a + row] + tints[a + row + 1]) * 0.25
			var shade := (float(posmod(hash(Vector3i(cell.x * 31 + i, cell.y * 17 + j, 7)), 1000)) / 1000.0 - 0.5) * 0.024
			tint = Color(tint.r + shade, tint.g + shade, tint.b + shade)
			builder.add_ground_triangle(points[a], points[a + 1], points[a + row + 1], tint)
			builder.add_ground_triangle(points[a], points[a + row + 1], points[a + row], tint)
	# Fili: trama sopra il tappeto, appena più alti; spighe chiare dove è color fieno.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([cell, around])
	for _blade in range(MEADOW_BLADES):
		var p := center + Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		var sample := _meadow_sample(p, cell, around, center, walls)
		var h: float = sample[0]
		if h < 0.05:
			continue
		var angle := rng.randf() * TAU
		var lean := rng.randf_range(0.1, 0.3)
		var tip_2d := p + Vector2(cos(angle), sin(angle)) * lean
		var base := Vector3(-p.x, 0.03 + h * 0.6, -p.y)
		var tip := Vector3(-tip_2d.x, 0.03 + h + rng.randf_range(0.12, 0.35) * (h + 0.2), -tip_2d.y)
		var shade := rng.randf_range(-0.03, 0.03)
		var tint: Color = sample[1]
		_meadow_cone(builder, base, tip, 0.05, Color(tint.r + shade, tint.g + shade, tint.b + shade))
		if float(sample[2]) > 0.5 and rng.randf() < 0.5:
			var direction := (tip - base).normalized()
			_meadow_cone(builder, tip - direction * 0.2, tip + direction * 0.03, 0.055, MEADOW_HEAD_COLOR)
	# Colori lineari come quelli dei modelli Blender: il prato piegato (meadow_drape) usa un materiale solo per tutto.
	var arrays := builder.arrays()
	var colors: PackedColorArray = arrays[2]
	for k in range(colors.size()):
		colors[k] = colors[k].srgb_to_linear()
	arrays[2] = colors
	return arrays


# Tappeto nel punto p (m locali del prato): [altezza, colore, peso delle spighe]. Bilineare (addolcita) fra i quattro
# centri di lotto attorno; un lotto non a prato prende la media degli altri tre. Poi macchie morbide, strisce dove è
# stoppia o terra dissodata, e la discesa a terra (altezza 0, colore del capanno) entro MEADOW_FADE dai lotti non a prato.
static func _meadow_sample(p: Vector2, cell: Vector2i, around: Array[int], center: Vector2, walls: Array[Vector2]) -> Array:
	var q := (p - center) / FIELD_CELL_METERS + Vector2(cell)
	var i0 := floori(q.x)
	var j0 := floori(q.y)
	var tu := smoothstep(0.0, 1.0, q.x - i0)
	var tv := smoothstep(0.0, 1.0, q.y - j0)
	var weights: Array[float] = [(1.0 - tu) * (1.0 - tv), tu * (1.0 - tv), (1.0 - tu) * tv, tu * tv]
	var corner_kinds: Array[int] = []
	var missing := 0.0
	var present := 0
	for k in range(4):
		var ax := i0 + (k % 2) - cell.x + 1
		var ay := j0 + (k / 2) - cell.y + 1
		var kind := around[clampi(ay, 0, 2) * 3 + clampi(ax, 0, 2)]
		corner_kinds.append(kind)
		if kind < 0:
			missing += weights[k]
		else:
			present += 1
	var height := 0.0
	var stripes := 0.0
	var heads := 0.0
	var color := Color(0, 0, 0)
	var dark := Color(0, 0, 0)
	var light := Color(0, 0, 0)
	for k in range(4):
		var kind := corner_kinds[k]
		if kind < 0:
			continue
		var w := weights[k] + missing / float(maxi(present, 1))
		height += MEADOW_HEIGHT[kind] * w
		stripes += MEADOW_STRIPES[kind] * w
		heads += MEADOW_HEADS[kind] * w
		color += MEADOW_COLOR[kind] * w
		dark += MEADOW_DARK[kind] * w
		light += MEADOW_LIGHT[kind] * w
	var wave := sin(p.x * 0.23 + sin(p.y * 0.17) * 2.0) * 0.5 + sin(p.y * 0.29 - p.x * 0.11) * 0.5
	color = color.lerp(dark if wave < 0.0 else light, absf(wave) * 0.4)
	color = color.lerp(dark, minf(1.0, (0.5 + 0.5 * sin(p.x * TAU / 3.0)) * 0.35 * stripes))
	var fade := 1.0
	var half := FIELD_CELL_METERS * 0.5
	for wall in walls:
		var d := Vector2(maxf(absf(p.x - wall.x) - half, 0.0), maxf(absf(p.y - wall.y) - half, 0.0)).length()
		fade = minf(fade, smoothstep(0.0, MEADOW_FADE, d))
	# Il colore scende verso il terreno solo dove c'è erba; la terra arata resta terra fino al bordo, come il campo.
	color = color.lerp(MEADOW_SHED_GROUND.lerp(color, fade), clampf((height - 0.05) / 0.07, 0.0, 1.0))
	color.a = 1.0
	return [height * fade, color, heads]


# Filo d'erba: cono a tre facce dalla base (anello orizzontale di raggio radius) alla punta, facce verso fuori.
static func _meadow_cone(builder: FlatMeshBuilder, base: Vector3, tip: Vector3, radius: float, color: Color) -> void:
	var ring: Array[Vector3] = []
	for k in range(3):
		var a := TAU * float(k) / 3.0
		ring.append(base + Vector3(cos(a), 0.0, sin(a)) * radius)
	for k in range(3):
		var a := ring[k]
		var b := ring[(k + 1) % 3]
		var outward := (a + b) * 0.5 - base
		if (tip - a).cross(b - a).dot(outward) >= 0.0:
			builder.add_triangle(a, b, tip, color)
		else:
			builder.add_triangle(a, tip, b, color)


# Forma di un pezzo di vallo per la sua maschera dei vicini (bit 1 << lato, N E S O = 0..3, LinearShape): angolo = il
# pezzo "angolo" girato per la sua coppia di lati; altrimenti il cumulo più un braccio per lato. Cantiere: la stessa
# forma schiacciata (EARTHWORK_CANTIERE_HEIGHT). Una forma per maschera e fase, fatta una volta.
static func _earthwork_mesh(mask: int, finished: bool, corner_domes: int = 3) -> Mesh:
	var key := (mask * 2 + (1 if finished else 0)) * 4 + corner_domes
	if _earthwork_meshes.has(key):
		return _earthwork_meshes[key]
	var squash := Vector3(1.0, 1.0 if finished else EARTHWORK_CANTIERE_HEIGHT, 1.0)
	var pieces: Array = []
	if EARTHWORK_CORNER_TURNS.has(mask):
		pieces.append([_load_mesh(String(EARTHWORK_CORNER_VARIANTS[corner_domes])), int(EARTHWORK_CORNER_TURNS[mask])])
	elif EARTHWORK_STRAIGHT_TURNS.has(mask):
		pieces.append([_load_mesh(EARTHWORK_STRAIGHT), int(EARTHWORK_STRAIGHT_TURNS[mask])])
	else:
		pieces.append([_load_mesh(EARTHWORK_CENTER), 0])
		for side in range(4):
			if mask & (1 << side):
				pieces.append([_load_mesh(EARTHWORK_ARM), side])
	var placed: Array = []
	for piece: Array in pieces:
		# Un quarto di giro in senso orario (visto dall'alto) per lato, come nella ricetta.
		var basis := Basis(Vector3.UP, -float(piece[1]) * PI / 2.0).scaled(squash)
		placed.append([piece[0], Transform3D(basis, Vector3.ZERO)])
	var result := _merge_meshes(placed)
	_earthwork_meshes[key] = result
	return result


# Maschere dei vicini dei pezzi di vallo e palizzata (stesso argine) della macrocella, per microcella (per le varianti
# dell'angolo).
static func _earthwork_masks(snapshot: BuildingModelsSnapshot3D) -> Dictionary:
	var masks := {}
	for i in range(snapshot.size()):
		var type_name := snapshot.type_names[i]
		if (type_name == EARTHWORK_TYPE or type_name == PALISADE_TYPE) and i < snapshot.linear_masks.size():
			masks[Vector2i(snapshot.centers[i].floor())] = snapshot.linear_masks[i]
	return masks


# Cumuli di un angolo di vallo (bit di EARTHWORK_CORNER_VARIANTS). Girato di t quarti di giro, il capo nord del pezzo
# sta sul lato t e quello est sul lato t + 1; su un capo niente cumulo se lì c'è un angolo di vallo o palizzata con i lati opposti ai
# due capi (continua la stessa diagonale). Un vicino fuori dalla macrocella non si vede: il cumulo resta.
static func _earthwork_corner_domes(cell: Vector2i, mask: int, earthwork_masks: Dictionary) -> int:
	var turns := int(EARTHWORK_CORNER_TURNS[mask])
	var sides := [turns, (turns + 1) % 4]
	var domes := 0
	for k in range(2):
		var side: int = sides[k]
		var other: int = sides[1 - k]
		var wanted := (1 << ((side + 2) % 4)) | (1 << ((other + 2) % 4))
		var neighbor := cell + Vector2i(LinearShape.SIDE_DIRECTIONS[side])
		if int(earthwork_masks.get(neighbor, -1)) != wanted:
			domes |= 1 << k
	return domes


# Edifici lineari composti dai pezzi secondo i vicini (vallo, sentiero): il modello non si gira con la porta.
static func is_composed_linear(type_name: String) -> bool:
	return type_name == EARTHWORK_TYPE or type_name == PATH_TYPE or type_name == PALISADE_TYPE \
		or type_name == STREAM_BARRIER_TYPE


# Forma di un pezzo di sbarramento sul ruscello per maschera e fase (vedi STREAM_BARRIER_TYPE). Una per combinazione.
static func _stream_barrier_mesh(mask: int, finished: bool) -> Mesh:
	var key := [mask, finished]
	if _stream_barrier_meshes.has(key):
		return _stream_barrier_meshes[key]
	var suffix := "" if finished else STREAM_BARRIER_SITE_SUFFIX
	var placed: Array = []
	if EARTHWORK_CORNER_TURNS.has(mask):
		placed.append([_load_mesh(STREAM_BARRIER_CORNER + suffix), _quarter_turns(int(EARTHWORK_CORNER_TURNS[mask]))])
	elif mask == 0:
		placed.append([_load_mesh(STREAM_BARRIER_ISOLATED + suffix), _quarter_turns(0)])
	else:
		for side in range(4):
			if mask & (1 << side):
				placed.append([_load_mesh(STREAM_BARRIER_ARM + suffix), _quarter_turns(side)])
	var result := _merge_meshes(placed)
	_stream_barrier_meshes[key] = result
	return result


# Forma di un pezzo di palizzata per maschera, fase e direzione (vedi PALISADE_TYPE). Una forma per combinazione, fatta
# una volta.
static func _palisade_mesh(mask: int, finished: bool, outward: Vector2, corner_domes: int = 3) -> Mesh:
	var leans: Array[Vector2] = []
	if finished:
		leans = PalisadeShape.lean_signature(mask, outward)
	var key := [mask, finished, leans, corner_domes]
	if _palisade_meshes.has(key):
		return _palisade_meshes[key]
	# L'argine è il vallo (già schiacciato nel cantiere).
	var placed: Array = [[_earthwork_mesh(mask, finished, corner_domes), Transform3D.IDENTITY]]
	if EARTHWORK_CORNER_TURNS.has(mask):
		var turns := int(EARTHWORK_CORNER_TURNS[mask])
		if finished:
			var across := PALISADE_CORNER_ACROSS.rotated(float(turns) * PI / 2.0)
			var variant := "a" if leans[0].dot(across) > 0.0 else "b"
			placed.append([_load_mesh(PALISADE_STAKES_CORNER + variant), _quarter_turns(turns)])
	else:
		var arm := 0
		for side in range(4):
			if mask & (1 << side) == 0:
				continue
			if finished:
				var direction: Vector2 = LinearShape.SIDE_DIRECTIONS[side]
				var variant := "a" if leans[arm].dot(Vector2(-direction.y, direction.x)) > 0.0 else "b"
				placed.append([_load_mesh(PALISADE_STAKES_ARM + variant), _quarter_turns(side)])
			arm += 1
		if finished and mask == 0 and leans[0] != Vector2.ZERO:
			var basis := Basis.looking_at(Vector3(leans[0].x, 0.0, leans[0].y), Vector3.UP)
			placed.append([_load_mesh(PALISADE_STAKES_ISOLATED), Transform3D(basis, Vector3.ZERO)])
	if not finished:
		placed.append([_load_mesh(PALISADE_CANTIERE), _quarter_turns(0)])
	var result := _merge_meshes(placed)
	_palisade_meshes[key] = result
	return result


# Un quarto di giro in senso orario (visto dall'alto) per lato, come nelle ricette dei pezzi lineari, più lo schiacciamento.
static func _quarter_turns(turns: int, scale: Vector3 = Vector3.ONE) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -float(turns) * PI / 2.0).scaled(scale), Vector3.ZERO)


# Forma di un pezzo di sentiero finito per la sua maschera dei vicini, come _earthwork_mesh: angolo girato per la sua
# coppia di lati, altrimenti il centro più un braccio per lato. Una forma per maschera, fatta una volta.
static func _path_mesh(mask: int) -> Mesh:
	if _path_meshes.has(mask):
		return _path_meshes[mask]
	var pieces: Array = []
	if EARTHWORK_CORNER_TURNS.has(mask):
		pieces.append([_load_mesh(PATH_CORNER), int(EARTHWORK_CORNER_TURNS[mask])])
	else:
		pieces.append([_load_mesh(PATH_CENTER), 0])
		for side in range(4):
			if mask & (1 << side):
				pieces.append([_load_mesh(PATH_ARM), side])
	var placed: Array = []
	for piece: Array in pieces:
		placed.append([piece[0], Transform3D(Basis(Vector3.UP, -float(piece[1]) * PI / 2.0), Vector3.ZERO)])
	var result := _merge_meshes(placed)
	_path_meshes[mask] = result
	return result


# Fonde più forme, ognuna con la sua trasformazione ([Mesh, Transform3D]), in una forma sola con una superficie per
# materiale (le texture restano). Forme mancanti (null) saltate.
static func _merge_meshes(placed: Array) -> ArrayMesh:
	var tools := {} # Material -> SurfaceTool
	for entry: Array in placed:
		var mesh: Mesh = entry[0]
		if mesh == null:
			continue
		for surface in range(mesh.get_surface_count()):
			var material := mesh.surface_get_material(surface)
			if not tools.has(material):
				var new_tool := SurfaceTool.new()
				new_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[material] = new_tool
			(tools[material] as SurfaceTool).append_from(mesh, surface, entry[1])
	var result := ArrayMesh.new()
	for material in tools:
		var tool: SurfaceTool = tools[material]
		tool.set_material(material)
		tool.commit(result)
	return result


# Forma del guado (finito o cantiere): i sassi di FORD_STONES (e FORD_HEAP nel cantiere) messi al loro posto e fusi in
# una forma sola, una superficie per materiale (la texture dei sassi resta). Fatta una volta per fase e allungamento.
# stretch (2026-11-26, ford_fit): la fila si allunga o si accorcia lungo z (le distanze tra i sassi, non i sassi), così
# la prima e l'ultima pietra stanno sulle due rive; il mucchietto del cantiere segue la sua riva.
# fill (2026-11-28): pietre di mezzo, solo per la fila del guado sul gradino (ford_span_fit); il guado su un tratto solo
# resta com'era anche quando ford_fit lo allunga.
static func ford_mesh(finished: bool, stretch: float = 1.0, fill: bool = false) -> Mesh:
	var key := "%s:%.2f:%s" % [finished, stretch, fill]
	if _ford_meshes.has(key):
		return _ford_meshes[key]
	var pieces: Array = []
	for k in range(FORD_STONES.size()):
		if finished or k == 0 or k == FORD_STONES.size() - 1:
			var stone: Array = FORD_STONES[k]
			pieces.append([stone[0], float(stone[1]) * stretch, 0.0, stone[2], stone[3], stone[4], FORD_SINK])
		# Fila lunga (2026-11-28, guado sul gradino): una pietra in più tra ogni coppia, dall'altra parte del zig-zag.
		if fill and finished and stretch >= FORD_FILL_STRETCH and k < FORD_STONES.size() - 1:
			var here: Array = FORD_STONES[k]
			var next: Array = FORD_STONES[k + 1]
			var extra: Array = FORD_FILL_STONES[k % FORD_FILL_STONES.size()]
			pieces.append([-(float(here[0]) + float(next[0])) * 0.5 + float(extra[0]), (float(here[1]) + float(next[1])) * 0.5 * stretch, 0.0,
				extra[1], extra[2], extra[3], FORD_SINK])
	if not finished:
		for heap_stone: Array in FORD_HEAP:
			var moved := heap_stone.duplicate()
			moved[1] = float(heap_stone[1]) * stretch
			pieces.append(moved + [FORD_HEAP_SINK])
	var placed: Array = []
	for piece: Array in pieces:
		var s := float(piece[4]) / FORD_PEBBLE_WIDTH
		var basis := Basis(Vector3.UP, deg_to_rad(float(piece[5]))).scaled(Vector3(s, s * FORD_VERTICAL, s))
		var xform := Transform3D(basis, Vector3(float(piece[0]), float(piece[2]) - float(piece[6]), float(piece[1])))
		placed.append([ModelMesh3D.load_mesh(FORD_ROCKS_DIR + String(piece[3]) + ".gltf"), xform])
	var result := _merge_meshes(placed)
	_ford_meshes[key] = result
	return result


# Il guado sul ruscello DISEGNATO (2026-11-26, richiesta utente): nel 3D il ruscello è una linea levigata
# (StreamMask3D.smooth_path) che in diagonale si scosta dalla scaletta di microcelle fino a mezza microcella, e il verso
# del guado della logica (ford_angle) scatta di 45°. Dalla maschera del ruscello attorno alla microcella del guado:
#   - "center": a metà tra le due sponde dell'acqua, sul punto più bagnato vicino alla microcella;
#   - "door": di traverso alla corrente in quel punto (canali B/A), come la fila del modello (lungo z);
#   - "stretch": quanto allungare la fila perché le pietre di testa stiano sulle sponde.
# Solo disegno: la logica (percorsi, velocità, piazzamento) resta sulla microcella. Senza maschera, o se l'acqua non si
# trova o non ha corrente (laghetto, slargo), resta tutto com'era.
const FORD_SEARCH_PIXELS := 3
const FORD_EDGE_WATER := 0.5
const FORD_MARCH_STEP := 0.05
const FORD_MARCH_MAX := 1.2
const FORD_BANK_MARGIN := 0.06
const FORD_HALF_LENGTH := 0.39
const FORD_STRETCH_MIN := 0.8
const FORD_STRETCH_MAX := 2.2
const FORD_STRETCH_QUANTUM := 0.1


static func ford_fit(stream_mask: Image, center: Vector2, door: Vector2) -> Dictionary:
	var result := {"center": center, "door": door, "stretch": 1.0}
	if stream_mask == null:
		return result
	var ppm := StreamMask3D.PIXELS_PER_MICROCELL
	var size := stream_mask.get_width()
	var center_px := Vector2i(int(floor(center.x * ppm)), int(floor(center.y * ppm)))
	# Il pixel più bagnato vicino alla microcella (a parità, il più vicino al suo centro).
	var best := Vector2i(-1, -1)
	var best_water := 0.0
	var best_distance := INF
	for dy in range(-FORD_SEARCH_PIXELS, FORD_SEARCH_PIXELS + 1):
		for dx in range(-FORD_SEARCH_PIXELS, FORD_SEARCH_PIXELS + 1):
			var px := center_px + Vector2i(dx, dy)
			if px.x < 0 or px.y < 0 or px.x >= size or px.y >= size:
				continue
			var water := stream_mask.get_pixel(px.x, px.y).r
			var distance := float(dx * dx + dy * dy)
			if water > best_water + 0.001 or (absf(water - best_water) <= 0.001 and distance < best_distance):
				best = px
				best_water = water
				best_distance = distance
	if best.x < 0 or best_water < FORD_EDGE_WATER:
		return result
	var pixel := stream_mask.get_pixel(best.x, best.y)
	var flow := Vector2(pixel.b * 2.0 - 1.0, pixel.a * 2.0 - 1.0)
	if flow.length() < 0.5:
		return result
	var across := flow.normalized().orthogonal()
	# Tiene il verso più vicino a quello della logica, così il mucchietto del cantiere resta dalla stessa parte.
	if door != Vector2.ZERO and across.dot(door) < 0.0:
		across = -across
	var wettest := (Vector2(best) + Vector2(0.5, 0.5)) / float(ppm)
	var forward := _ford_water_reach(stream_mask, wettest, across)
	var backward := _ford_water_reach(stream_mask, wettest, -across)
	var stretch := (((forward + backward) * 0.5 + FORD_BANK_MARGIN) / FORD_HALF_LENGTH)
	stretch = clampf(snappedf(stretch, FORD_STRETCH_QUANTUM), FORD_STRETCH_MIN, FORD_STRETCH_MAX)
	result["center"] = wettest + across * (forward - backward) * 0.5
	result["door"] = across
	result["stretch"] = stretch
	return result


# Guado sul gradino diagonale (2026-11-28): la fila decisa dal gioco (StreamMicrocellService.ford_span, [inizio, fine] in
# microcelle della cella), da un bordo esterno all'altro delle due microcelle. Stesse chiavi di ford_fit; la fila del
# modello va lungo z, quindi "door" è il verso della fila e "stretch" porta le pietre di testa a fine fila (meno il margine
# sulle rive). Allungamento a passi di FORD_STRETCH_QUANTUM come ford_fit, per riusare le forme già fatte.
# Le pietre solo sull'acqua (2026-11-29, richiesta utente: sulla riva asciutta, più alta della quota del guado, le pietre
# di testa finivano sotto il prato): lungo la linea della fila si cerca l'acqua disegnata dal suo centro (che sul gradino
# cade sulla diagonale del ruscello) e la fila si accorcia fino alle due sponde, come ford_fit; la parte asciutta la
# copre il raccordo col sentiero (ford_links, _add_ford_link_arms). Senza maschera, o se al centro non c'è acqua, la
# fila resta su tutta la lunghezza.
static func ford_span_fit(span: PackedVector2Array, stream_mask: Image = null) -> Dictionary:
	var along := (span[1] - span[0]).normalized()
	var middle := (span[0] + span[1]) * 0.5
	var half_length := StreamMicrocellService.ford_span_half_length(span)
	var result := {"center": middle, "door": along,
		"stretch": maxf(snappedf(half_length / FORD_HALF_LENGTH, FORD_STRETCH_QUANTUM), FORD_STRETCH_MIN)}
	if stream_mask == null or _stream_water_at(stream_mask, middle) < FORD_EDGE_WATER:
		return result
	var forward := _ford_water_reach(stream_mask, middle, along)
	var backward := _ford_water_reach(stream_mask, middle, -along)
	var stretch := (((forward + backward) * 0.5 + FORD_BANK_MARGIN) / FORD_HALF_LENGTH)
	result["stretch"] = clampf(snappedf(stretch, FORD_STRETCH_QUANTUM), FORD_STRETCH_MIN, FORD_STRETCH_MAX)
	result["center"] = middle + along * (forward - backward) * 0.5
	return result


# Quanto si cammina da `from` lungo `direction` (microcelle) prima di uscire dall'acqua della maschera.
static func _ford_water_reach(stream_mask: Image, from: Vector2, direction: Vector2) -> float:
	var ppm := float(StreamMask3D.PIXELS_PER_MICROCELL)
	var size := stream_mask.get_width()
	var distance := 0.0
	while distance < FORD_MARCH_MAX:
		var next := distance + FORD_MARCH_STEP
		var point := (from + direction * next) * ppm
		var px := clampi(int(floor(point.x)), 0, size - 1)
		var py := clampi(int(floor(point.y)), 0, size - 1)
		if stream_mask.get_pixel(px, py).r < FORD_EDGE_WATER:
			return distance
		distance = next
	return distance


# Quota del guado: la media dei quattro angoli della sua microcella come li fa il terreno 3D (TerrainMesh3D: ondulazione
# meno il letto del ruscello), così le pietre stanno sulla riva scavata e non a livello del prato.
static func _ford_ground(base_global: Vector2, center: Vector2, stream_mask: Image) -> float:
	var i := int(floor(center.x))
	var j := int(floor(center.y))
	var total := 0.0
	for corner in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
		var h := GroundHeight3D.land_height(base_global.x + corner.x, base_global.y + corner.y)
		if stream_mask != null:
			h -= StreamMask3D.bed_depth_at(stream_mask, corner.x, corner.y)
		total += h
	return total / 4.0


static func _load_mesh(model_name: String) -> Mesh:
	return ModelMesh3D.load_mesh(MODEL_DIR + model_name + ".glb")
