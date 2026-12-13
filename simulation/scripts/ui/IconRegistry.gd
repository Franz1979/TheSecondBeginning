class_name IconRegistry
extends RefCounted

# Registro centrale di icone-emoji per dominio (2026-09-09, richiesta utente — "fai una cosa
# generica... in cui potremo mettere tutte le icone che ci servono"). Nessuno stato (RefCounted,
# solo costanti/funzioni statiche, mai istanziato) — stesso principio "fabbrica statica" già usato
# da TaskFactory/CaloricCalculator. Vive in simulation/scripts/ui/ insieme a IconButtonRow/
# PebbleCircleIcon/AnimalSilhouetteIcon: stessa cartella già stabilita per componenti/dati di
# presentazione puramente visivi, indipendentemente dal fatto che il game state che rappresentano
# viva in simulation/ o gameplay/ (vedi CLAUDE.md, confine Building/simulation — qui non si applica:
# non c'è stato, solo lookup).
#
# Un Dictionary SEPARATO per dominio (non uno solo con chiavi tipo "resource:pebble"): un dominio
# nuovo (es. tool, quando arriverà un vero sistema di equip) si aggiunge come una nuova costante +
# un nuovo getter accanto a questi, senza inventare uno schema di namespacing dentro le chiavi
# stringa esistenti.

# Icone-EMOJI per SecondaryResourceRules.secondary_resource_name (2026-09-09, primo consumatore:
# HumanIndividualInfoPanel._update_carried_resource_box, il riquadro risorsa trasportata — vedi lì
# per il fallback all'iniziale maiuscola quando una risorsa non ha ancora una voce né qui né in
# RESOURCE_ICON_NODES sotto). VUOTO oggi apposta: "pebble"/"stick" (i primi due popolati) sono
# passati entrambi a icone DISEGNATE (vedi RESOURCE_ICON_NODES sotto, get_resource_icon_node) dopo
# due giri di feedback sulle emoji disponibili — 🪨 legge come UN macigno singolo, non "tanti
# sassolini sparsi"; 🥢 legge come bacchette da tavola, 🪵 è più adatto a un futuro "wood"
# (materiale da costruzione DISTINTO, vedi hut.tres.required_materials, ancora senza .tres/icona
# propria — 🪵/🪨 restano liberi per quando "wood"/"stone" diventeranno vere risorse). Nessun emoji
# Unicode rende bene "rametti sparsi"/"ghiaia", stesso identico problema già risolto a mano per
# PebbleCircleIcon (vedi sotto). Questo Dictionary resta comunque il punto d'ingresso per una futura
# risorsa che un emoji SEMPLICE rappresenta già bene (es. un domani "egg" -> 🥚).
#
# "eggs" (2026-09-18, richiesta utente - uova raccoglibili per microcella): l'emoji uovo rende
# già bene da sé il concetto - esattamente il caso "emoji semplice" anticipato nel commento sopra,
# nessuna icona disegnata a mano necessaria a differenza di pebble/stick/berry/ecc. sotto.
#
# "wild_vegetables" (2026-09-19, richiesta utente - verdure selvatiche raccoglibili per
# microcella): l'emoji verdura a foglia rende già bene il concetto, stesso principio di eggs sopra.
#
# "medicinal_herbs" (2026-09-19, richiesta utente - erbe medicinali): 🌿 rende già bene una pianta
# officinale, stesso principio di wild_vegetables sopra. Consultato dal pannello dell'individuo
# (HumanIndividualInfoPanel), da BuildingInfoPanel e da OptionChoiceDialog.
const RESOURCE_ICONS := {
	# Acqua nelle ricette (2026-12-10, richiesta utente: prima usciva l'iniziale "W").
	"water": "💧",
	"eggs": "🥚",
	"wild_vegetables": "🥬",
	"medicinal_herbs": "🌿",
	# "fiber_rope" (2026-09-23, richiesta utente - corda di fibre, primo prodotto del sistema di produzione): emoji
	# nodo provvisorio.
	"fiber_rope": "🪢",
	# Corda di lino (2026-11-15, richiesta utente): emoji provvisoria, il nome nel tooltip la distingue.
	"flax_rope": "🪢",
	# Infuso di erbe (2026-10-25, richiesta utente — capanna del guaritore): emoji provvisoria.
	"herbal_infusion": "🍵",
	# Unguento di erbe e steccatura (2026-10-25, richiesta utente — rimedi delle ferite): emoji provvisorie.
	"herbal_ointment": "🫙",
	"splint": "🩼",
	# Legna da ardere (2026-10-16, legnaia): ciocchi spaccati da un tronco.
	"firewood": "🪵",
	# Detriti (2026-10-18, macerie da portare alla Fossa dei rifiuti): emoji provvisorio.
	"debris": "🧱",
	# Vaso da semi (2026-11-13, richiesta utente): emoji provvisoria.
	"seed_jar": "🏺",
}


# Icone DISEGNATE A MANO (Control, non emoji) per SecondaryResourceRules.secondary_resource_name
# (2026-09-09, richiesta utente) — stesso principio già in uso per BuildingRules "pebble_circle"
# (PebbleCircleIcon sotto): quando nessun emoji Unicode rende bene il concetto, un piccolo Control
# con solo _draw() lo sostituisce. "pebble" -> PebbleIcon (sassolini piccoli sparsi, non un macigno
# singolo), "stick" -> StickIcon (rametti spezzati, non bacchette/tronco). Ogni chiamata a
# get_resource_icon_node ritorna una ISTANZA NUOVA (.new(), mai condivisa): un Control non può
# avere più di un parent contemporaneamente, stesso principio già seguito da BuildBar per
# PebbleCircleIcon.new(). Il chiamante (HumanIndividualInfoPanel) decide dove/come inserirla.
#
# preload(), non il nome classe nudo (bugfix: "Assigned value for constant... isn't a constant
# expression" — un riferimento diretto a class_name dentro un Dictionary letterale non è una
# constant expression valida per GDScript, preload() sì, stesso identico valore risolto).
const RESOURCE_ICON_NODES := {
	"pebble": preload("res://simulation/scripts/ui/PebbleIcon.gd"),
	"stick": preload("res://simulation/scripts/ui/StickIcon.gd"),
	# "plant_fiber" (2026-09-16, richiesta utente — proposta mostrata in artifact e approvata):
	# fascio di fibre curve legate da un nodo, stesso principio "nessun emoji rende bene il
	# concetto" già documentato sopra per pebble/stick — vedi PlantFiberIcon.gd.
	"plant_fiber": preload("res://simulation/scripts/ui/PlantFiberIcon.gd"),
	# "berry" (2026-09-17, richiesta utente — proposta mostrata in artifact e approvata: "ok
	# bello"): grappolo di 3 bacche con riflesso e stelo/fogliolina, stesso principio "nessun emoji
	# rende bene il concetto" già documentato sopra — vedi BerryIcon.gd.
	"berry": preload("res://simulation/scripts/ui/BerryIcon.gd"),
	# "acorn" (2026-09-17, richiesta utente — seconda risorsa della catena "fruit stock" generica
	# dopo berry, stesso schema icona): due ghiande, corpo+cappuccio ellittici — vedi AcornIcon.gd.
	"acorn": preload("res://simulation/scripts/ui/AcornIcon.gd"),
	# "fruit" (2026-09-17, richiesta utente — terza risorsa della catena "fruit stock" generica,
	# TREE/domesticable_fruit, stesso schema icona): due mele, corpo circolare+stelo+fogliolina —
	# vedi FruitIcon.gd.
	"fruit": preload("res://simulation/scripts/ui/FruitIcon.gd"),
	# "mushroom" (2026-09-17, richiesta utente — quarta risorsa TERRAIN_SCATTERED a capacità
	# propria per lotto dopo pebble/stick/plant_fiber, modello stick): due funghi, cappello+gambo —
	# vedi MushroomIcon.gd.
	"mushroom": preload("res://simulation/scripts/ui/MushroomIcon.gd"),
	# Semi selvatici (2026-11-14, richiesta utente — prima emoji 🌾): spiga selvatica con semi sciolti, vedi WildSeedsIcon.gd.
	"wild_seeds": preload("res://simulation/scripts/ui/WildSeedsIcon.gd"),
	# Grano selvatico (2026-11-15): la stessa spiga, colori del grano (WildWheatIcon).
	"wild_wheat": preload("res://simulation/scripts/ui/WildWheatIcon.gd"),
	# Orzo domestico (2026-11-15): la stessa spiga, chicchi più pieni e dorati (DomesticBarleyIcon).
	"domestic_barley": preload("res://simulation/scripts/ui/DomesticBarleyIcon.gd"),
	# Semola d'orzo (2026-11-15): chicchi spezzati chiari (BarleyGroatsIcon).
	"barley_groats": preload("res://simulation/scripts/ui/BarleyGroatsIcon.gd"),
	# Grano domestico, farina, pita e pane (2026-11-15).
	"domestic_wheat": preload("res://simulation/scripts/ui/DomesticWheatIcon.gd"),
	"wheat_flour": preload("res://simulation/scripts/ui/WheatFlourIcon.gd"),
	"barley_pita": preload("res://simulation/scripts/ui/BarleyPitaIcon.gd"),
	"wheat_bread": preload("res://simulation/scripts/ui/WheatBreadIcon.gd"),
	# Segale domestica, farina di segale e pane nero (2026-11-15).
	"domestic_rye": preload("res://simulation/scripts/ui/DomesticRyeIcon.gd"),
	"rye_flour": preload("res://simulation/scripts/ui/RyeFlourIcon.gd"),
	"rye_bread": preload("res://simulation/scripts/ui/RyeBreadIcon.gd"),
	# Avena domestica, fiocchi d'avena e galletta (2026-11-15).
	"domestic_oats": preload("res://simulation/scripts/ui/DomesticOatsIcon.gd"),
	"oat_flakes": preload("res://simulation/scripts/ui/OatFlakesIcon.gd"),
	"oat_cake": preload("res://simulation/scripts/ui/OatCakeIcon.gd"),
	# Paglia (2026-11-15): covone di steli legati (StrawIcon).
	"straw": preload("res://simulation/scripts/ui/StrawIcon.gd"),
	# Fieno (2026-12-06): mucchietto sciolto di erba secca verde-gialla, senza laccio (HayIcon).
	"hay": preload("res://simulation/scripts/ui/HayIcon.gd"),
	# Letame (2026-11-17): mucchio bruno con fili di paglia (ManureIcon).
	"manure": preload("res://simulation/scripts/ui/ManureIcon.gd"),
	# Segale selvatica (2026-11-15, era il miglio): la stessa spiga, grigio-verde (WildRyeIcon).
	"wild_rye": preload("res://simulation/scripts/ui/WildRyeIcon.gd"),
	# Avena selvatica (2026-11-15): la stessa spiga, beige-verdolina (WildOatsIcon).
	"wild_oats": preload("res://simulation/scripts/ui/WildOatsIcon.gd"),
	# Lino selvatico (2026-11-15): steli con fiorellino azzurro (WildFlaxIcon).
	"wild_flax": preload("res://simulation/scripts/ui/WildFlaxIcon.gd"),
	"flax_seeds": preload("res://simulation/scripts/ui/FlaxSeedsIcon.gd"),
	"flax_fiber": preload("res://simulation/scripts/ui/FlaxFiberIcon.gd"),
	"flax_thread": preload("res://simulation/scripts/ui/FlaxThreadIcon.gd"),
	# Attrezzi agricoli (2026-11-15): bastone da scavo e falcetto di selce, disegnati.
	"digging_stick": preload("res://simulation/scripts/ui/DiggingStickIcon.gd"),
	"flint_sickle": preload("res://simulation/scripts/ui/FlintSickleIcon.gd"),
	# Mortaio e macina a sella (2026-11-15, Casa delle granaglie).
	"grain_mortar": preload("res://simulation/scripts/ui/GrainMortarIcon.gd"),
	"saddle_quern": preload("res://simulation/scripts/ui/SaddleQuernIcon.gd"),
	# Primi attrezzi (2026-09-24, richiesta utente — gli emoji 🔱/🔪 leggevano come forcone e coltello
	# moderno): bastone appuntito con punta indurita al fuoco, e scheggia di selce senza manico — vedi
	# WoodenSpearIcon.gd/StoneKnifeIcon.gd.
	"wooden_spear": preload("res://simulation/scripts/ui/WoodenSpearIcon.gd"),
	# Lancia con punta di pietra (2026-10-04): modello migliore di wooden_spear, punta di pietra ben visibile.
	"stone_spear": preload("res://simulation/scripts/ui/StoneSpearIcon.gd"),
	# Accetta rudimentale (2026-10-04): manico in diagonale, testa di pietra legata.
	"stone_axe": preload("res://simulation/scripts/ui/StoneAxeIcon.gd"),
	# Arco e mazzo di frecce (2026-10-04).
	"bow": preload("res://simulation/scripts/ui/BowIcon.gd"),
	"arrow_bundle": preload("res://simulation/scripts/ui/ArrowBundleIcon.gd"),
	"stone_knife": preload("res://simulation/scripts/ui/StoneKnifeIcon.gd"),
	# Punteruolo d'osso (2026-09-27, richiesta utente): scheggia d'osso sottile e appuntita — vedi BoneAwlIcon.gd.
	"bone_awl": preload("res://simulation/scripts/ui/BoneAwlIcon.gd"),
	# Fuso (2026-12-13, Filatura): asta, filo avvolto e fusaiola d'osso.
	"spindle": preload("res://simulation/scripts/ui/SpindleIcon.gd"),
	# Sacca di pelle (2026-09-27, richiesta utente): sacchetto di cuoio chiuso da un laccio — vedi HideBagIcon.gd.
	"hide_bag": preload("res://simulation/scripts/ui/HideBagIcon.gd"),
	# Travois (2026-10-23).
	"travois": preload("res://simulation/scripts/ui/TravoisIcon.gd"),
	# Sacca di pelle essiccata (2026-10-04): modello migliore di hide_bag, stessa sagoma nel colore della pelle essiccata.
	"dried_hide_bag": preload("res://simulation/scripts/ui/DriedHideBagIcon.gd"),
	# Sacca di pelle affumicata (2026-10-25): la più durevole, stessa sagoma nel bruno della pelle affumicata col fumo.
	"smoked_hide_bag": preload("res://simulation/scripts/ui/SmokedHideBagIcon.gd"),
	# Otre (2026-10-30, sete): pelle affumicata col collo legato, il tappo e una goccia.
	"waterskin": preload("res://simulation/scripts/ui/WaterskinIcon.gd"),
	# Pesca (2026-10-31): lenza (matassina di corda con lo stecchino d'osso) e pesce crudo (trota di profilo).
	"fishing_line": preload("res://simulation/scripts/ui/FishingLineIcon.gd"),
	# Rete per uccelli (2026-11-07, capanna del trappoliere): due paletti con la rete tesa.
	"bird_net": preload("res://simulation/scripts/ui/BirdNetIcon.gd"),
	"fish_trap": preload("res://simulation/scripts/ui/FishTrapIcon.gd"),
	# Mazzo di lacci (2026-11-09): due paletti con il cappio teso.
	"snare": preload("res://simulation/scripts/ui/SnareIcon.gd"),
	# Pali per fossa (2026-11-11): fascio di pali appuntiti legati.
	"stake_pit": preload("res://simulation/scripts/ui/StakePitIcon.gd"),
	# Cesto a caduta (2026-11-12, cattura viva): cesto rovesciato sollevato su un bastoncino.
	"drop_basket": preload("res://simulation/scripts/ui/DropBasketIcon.gd"),
	# Imbuto di caccia (2026-11-18, cattura viva dei grossi): fascio di pali con la corda.
	"hunting_funnel": preload("res://simulation/scripts/ui/HuntingFunnelIcon.gd"),
	"halter": preload("res://simulation/scripts/ui/HalterIcon.gd"),
	"fish_meat": preload("res://simulation/scripts/ui/FishMeatIcon.gd"),
	# Pesce cotto, essiccato e affumicato (2026-10-31): la sagoma del pesce crudo con i propri colori e dettagli.
	"cooked_fish": preload("res://simulation/scripts/ui/CookedFishIcon.gd"),
	"dried_fish": preload("res://simulation/scripts/ui/DriedFishIcon.gd"),
	"smoked_fish": preload("res://simulation/scripts/ui/SmokedFishIcon.gd"),
	# Vestiario (2026-10-11, richiesta utente): pelliccia di base (pelle col pelo, toni grigi) e, per il secondo livello,
	# pelli lavorate — vedi FurDressIcon/FurCapIcon/WorkedHideDressIcon/WorkedHideCapIcon. Gli altri capi usano ApparelIcon.
	"fur_dress": preload("res://simulation/scripts/ui/FurDressIcon.gd"),
	"fur_cap": preload("res://simulation/scripts/ui/FurCapIcon.gd"),
	"worked_hide_dress": preload("res://simulation/scripts/ui/WorkedHideDressIcon.gd"),
	"worked_hide_cap": preload("res://simulation/scripts/ui/WorkedHideCapIcon.gd"),
	# Prodotti della macellazione (2026-09-26, richiesta utente — icone provvisorie): carne, pelle, tendini,
	# ossa — vedi MeatIcon.gd/HideIcon.gd/SinewIcon.gd/BoneIcon.gd.
	"meat": preload("res://simulation/scripts/ui/MeatIcon.gd"),
	# "cooked_meat" (2026-09-26, richiesta utente — icona provvisoria): vedi CookedMeatIcon.gd.
	"cooked_meat": preload("res://simulation/scripts/ui/CookedMeatIcon.gd"),
	"hide": preload("res://simulation/scripts/ui/HideIcon.gd"),
	# Prodotti dell'essiccazione (2026-10-03, richiesta utente — icone provvisorie): vedi DriedMeatIcon.gd/DriedHideIcon.gd.
	"dried_meat": preload("res://simulation/scripts/ui/DriedMeatIcon.gd"),
	"dried_hide": preload("res://simulation/scripts/ui/DriedHideIcon.gd"),
	# Prodotti dell'affumicatoio (2026-10-03, richiesta utente — icone provvisorie): vedi SmokedMeatIcon.gd/SmokedHideIcon.gd.
	"smoked_meat": preload("res://simulation/scripts/ui/SmokedMeatIcon.gd"),
	"smoked_hide": preload("res://simulation/scripts/ui/SmokedHideIcon.gd"),
	"sinew": preload("res://simulation/scripts/ui/SinewIcon.gd"),
	"bone": preload("res://simulation/scripts/ui/BoneIcon.gd"),
	"clay": preload("res://simulation/scripts/ui/ClayIcon.gd"),
	"clay_jar": preload("res://simulation/scripts/ui/ClayJarIcon.gd"),
	# Ciotola di terracotta (2026-11-07, richiesta utente — prima emoji, e pallino sulla mappa): vedi ClayBowlIcon.gd.
	"clay_bowl": preload("res://simulation/scripts/ui/ClayBowlIcon.gd"),
	# Ciotola di pietra (2026-11-28, richiesta utente — prima emoji 🥣, azzurra): vedi StoneBowlIcon.gd.
	"stone_bowl": preload("res://simulation/scripts/ui/StoneBowlIcon.gd"),
}


# Icone per BuildingRules.building_name/Building.building_type_name (2026-09-09, richiesta utente
# — MIGRATE qui da BuildBar._ready, che prima le teneva come stringhe inline: "l'icona capanna
# potrei usarla sia nel button che magari in un'altra view", stesso motivo per cui esiste questo
# intero file invece di un fix locale a BuildBar). Chiavi = building_type_name, STESSA convenzione
# di BuildBar.BUILDING_SLOT_INDEX_BY_TYPE, non un enum chiuso: coerente col resto del progetto,
# dove building_type_name è sempre la chiave di confronto (mai il nome del file .tres).
#
# "pebble_circle" ASSENTE apposta da QUESTO Dictionary (emoji): non ha un'icona emoji, nessun emoji
# Unicode rende bene "cerchio di sassolini" (due giri di feedback: 🗿 leggeva come una testa dell'Isola
# di Pasqua, 🪨 come un mucchio di sassi). Ha invece un Control disegnato a mano — vedi
# BUILDING_ICON_NODES/get_building_icon_node sotto, STESSO principio già in uso per "pebble"/"stick"
# in RESOURCE_ICON_NODES sopra (BUGFIX 2026-09-09: prima PebbleCircleIcon.new() era istanziata
# direttamente e solo in BuildBar.gd, l'unica icona disegnata rimasta fuori da questo registro
# centrale — commento qui obsoleto di conseguenza, corretto).
#
# "🔨" (martello, azione "apri il menu costruzione" in BuildBar.main_row) NON è qui: non
# rappresenta un tipo di edificio, è un glifo di azione UI — dominio diverso, nessun bisogno di
# generalizzarlo finché non serve altrove.
#
# "deposit_site" e "dirt_ground" ASSENTI da questo Dictionary (2026-09-19, richiesta utente): erano
# emoji (🟫/🟤), ora hanno un'icona DISEGNATA (DepositSiteIcon/DirtGroundIcon, vedi
# BUILDING_ICON_NODES sotto) che riproduce sagoma, colori e bordo del rendering sulla mappa — un
# emoji non poteva farlo. get_building_icon ritorna quindi "" per entrambi: il chiamante usa
# get_building_icon_node (vedi BuildBar._ready).
const BUILDING_ICONS := {
	"hut": "🛖",
	# Stick Tent (2026-09-12, richiesta utente — collegamento UI/rendering) — "⛺" rende già bene da
	# sé "tenda", nessun problema di leggibilità come per pebble_circle sopra: non serve un'icona
	# disegnata a mano.
	"stick_tent": "⛺",
	# Tenda di pelli (2026-09-27, richiesta utente) — icona provvisoria, la stessa della tenda di rami.
	"hide_tent": "⛺",
	# Focolare (2026-09-23, richiesta utente) — emoji provvisorio, già leggibile da sé.
	"campfire": "🔥",
	# Capanna dell'attrezzista (2026-09-24, richiesta utente) — emoji provvisorio.
	"toolmaker_hut": "🛠️",
	# Capanna del guaritore (2026-10-25, richiesta utente) — emoji di riserva, la barra usa HealerHutIcon.
	"healer_hut": "🌿",
	# Capanna del vasellaio (2026-11-03, richiesta utente) — emoji di riserva, la barra usa PotterHutIcon.
	"potter_hut": "🏺",
	# Tettoia dell'acqua (2026-11-06) — emoji di riserva, la barra usa WaterShelterIcon.
	"water_shelter": "💧",
	# Capanna del trappoliere (2026-11-07) — emoji di riserva, la barra usa TrapperHutIcon.
	"trapper_hut": "🪤",
	# Tettoia delle gabbie (2026-11-12) — emoji di riserva, la barra usa CageShelterIcon.
	"cage_shelter": "🐇",
	# Conigliera e pollaio (2026-11-13, segnaposto) — emoji di riserva, la barra usa RabbitHutchIcon / ChickenCoopIcon.
	"rabbit_hutch": "🐰",
	"domestication_pen": "🐐",
	"stable": "🐄",
	"chicken_coop": "🐔",
	# Piccolo granaio (2026-11-15) — emoji di riserva, la barra usa SmallGranaryIcon.
	"small_granary": "🌾",
	# Forno d'argilla (2026-11-15) — emoji di riserva, la barra usa ClayOvenIcon.
	"clay_oven": "🍞",
	# Appezzamento (2026-11-15) — emoji di riserva, la barra usa FieldPlotIcon.
	"field_plot": "🟫",
	# Filatoio (2026-11-15, segnaposto) — emoji di riserva, la barra usa SpinningHutIcon.
	"spinning_hut": "🧵",
	# Capanna del contadino (2026-11-15) — emoji di riserva, la barra usa FarmerHutIcon.
	"farmer_hut": "🧑‍🌾",
	# Orto delle prove (2026-11-15) — emoji di riserva, la barra usa TrialGardenIcon.
	"trial_garden": "🌱",
	# Campo con capanno (2026-11-15) — emoji di riserva, la barra usa FieldIcon.
	"field": "🌾",
	# Prato da foraggio e il suo appezzamento (2026-12-02) — emoji di riserva, la barra usa HayMeadowIcon.
	"hay_meadow": "🌿",
	"hay_meadow_plot": "🌿",
}


# Icone DISEGNATE A MANO per BuildingRules.building_name/Building.building_type_name (2026-09-09,
# richiesta utente — "quel commento è obsoleto... farei come facciamo sia per sticks icon che per
# pebble icon, che passano nell'icon registry"): stesso identico principio/stessa struttura di
# RESOURCE_ICON_NODES sopra, dominio edifici invece che risorse. "pebble_circle" è l'unica entry per
# ora (vedi commento su BUILDING_ICONS sopra per il perché non ha un'icona emoji).
const BUILDING_ICON_NODES := {
	"pebble_circle": preload("res://simulation/scripts/ui/PebbleCircleIcon.gd"),
	# Tende (2026-10-03, richiesta utente): icone disegnate con lo stesso disegno della mappa (TentShapes), al posto
	# dell'emoji ⛺ condivisa — vedi HideTentIcon.gd/StickTentIcon.gd.
	"hide_tent": preload("res://simulation/scripts/ui/HideTentIcon.gd"),
	"stick_tent": preload("res://simulation/scripts/ui/StickTentIcon.gd"),
	# "deposit_site" (2026-09-19, richiesta utente): stessa sagoma, riempimento e bordo dell'edificio
	# piazzato (DepositSiteShape) + un mucchio di tre sacchi di iuta che la distingue dalla terra
	# battuta — vedi DepositSiteIcon.
	"deposit_site": preload("res://simulation/scripts/ui/DepositSiteIcon.gd"),
	# "dirt_ground" (2026-09-19, richiesta utente): quadrato a tutto slot, senza bordo, del colore base
	# del rendering con le stesse macchie — vedi DirtGroundIcon/DirtGroundPattern.
	"dirt_ground": preload("res://simulation/scripts/ui/DirtGroundIcon.gd"),
	# Edifici segnaposto (2026-09-26, richiesta utente — icone provvisorie, stesso disegno della mappa via
	# PlaceholderBuildingShapes): graticcio, affumicatoio, sepoltura, vallo di terra.
	"drying_rack": preload("res://simulation/scripts/ui/DryingRackIcon.gd"),
	"smokehouse": preload("res://simulation/scripts/ui/SmokehouseIcon.gd"),
	"burial": preload("res://simulation/scripts/ui/BurialIcon.gd"),
	"earthwork": preload("res://simulation/scripts/ui/EarthworkIcon.gd"),
	# Palizzata (2026-10-23): evoluzione del vallo, stesso disegno a pezzi.
	"palisade": preload("res://simulation/scripts/ui/PalisadeIcon.gd"),
	# Cancello (2026-10-23).
	"gate": preload("res://simulation/scripts/ui/GateIcon.gd"),
	# Sbarramento sul ruscello (2026-12-13): tratto dritto del disegno della mappa su una striscia d'acqua.
	"stream_barrier": preload("res://simulation/scripts/ui/StreamBarrierIcon.gd"),
	# Sentiero di ciottoli (2026-10-16, richiesta utente): tratto dritto del disegno della mappa (LinearShapes).
	"pebble_path": preload("res://simulation/scripts/ui/PebblePathIcon.gd"),
	# Guado di pietre (2026-10-31): pietre piatte in fila su una striscia d'acqua.
	"stone_ford": preload("res://simulation/scripts/ui/StoneFordIcon.gd"),
	# Spiazzo delle feste (2026-10-17): stesso disegno della mappa (FeastGroundShape).
	"feast_ground": preload("res://simulation/scripts/ui/FeastGroundIcon.gd"),
	# Cerchio del consiglio (2026-10-26): stesso disegno della mappa (CouncilCircleShape).
	"council_circle": preload("res://simulation/scripts/ui/CouncilCircleIcon.gd"),
	# Cerchio delle stelle (2026-10-27): lo stesso senza sedute.
	"star_circle": preload("res://simulation/scripts/ui/StarCircleIcon.gd"),
	# Pietre impilate (2026-10-02, richiesta utente): pila verticale di sassi, stesso disegno della mappa.
	"stacked_stones": preload("res://simulation/scripts/ui/StackedStonesIcon.gd"),
	# Capanna di stoccaggio (2026-10-03, richiesta utente): stesso disegno della mappa (StorageHutShape).
	"storage_hut": preload("res://simulation/scripts/ui/StorageHutIcon.gd"),
	# Deposito coperto (2026-10-04, richiesta utente): spiazzo del sito di deposito con la tettoia (CoveredDepotShape).
	"covered_depot": preload("res://simulation/scripts/ui/CoveredDepotIcon.gd"),
	# Legnaia (2026-10-08, richiesta utente — segnaposto): stesso disegno della mappa (PlaceholderBuildingShapes).
	"woodshed": preload("res://simulation/scripts/ui/WoodshedIcon.gd"),
	# Appoggio per travois (2026-10-23).
	"travois_rack": preload("res://simulation/scripts/ui/TravoisRackIcon.gd"),
	# Pagliaio (2026-11-15): quattro trespoli pieni (HaystackShape).
	"haystack": preload("res://simulation/scripts/ui/HaystackIcon.gd"),
	# Capanna del vestiario (2026-10-11, segnaposto): stesso schema della legnaia.
	"clothing_hut": preload("res://simulation/scripts/ui/ClothingHutIcon.gd"),
	# Capanna del guaritore (2026-10-25): vista di fronte con i mazzetti di erbe appesi.
	"healer_hut": preload("res://simulation/scripts/ui/HealerHutIcon.gd"),
	# Capanna del vasellaio (2026-11-03): lo stesso disegno della mappa (PotterHutShape).
	"potter_hut": preload("res://simulation/scripts/ui/PotterHutIcon.gd"),
	# Tettoia dell'acqua (2026-11-06): lo stesso disegno della mappa (WaterShelterShape), con le giare.
	"water_shelter": preload("res://simulation/scripts/ui/WaterShelterIcon.gd"),
	# Capanna del trappoliere (2026-11-07): lo stesso disegno della mappa (TrapperHutShape).
	"trapper_hut": preload("res://simulation/scripts/ui/TrapperHutIcon.gd"),
	# Tettoia delle gabbie (2026-11-12): lo stesso disegno della mappa (CageShelterShape).
	"cage_shelter": preload("res://simulation/scripts/ui/CageShelterIcon.gd"),
	# Conigliera e pollaio (2026-11-13, segnaposto): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"rabbit_hutch": preload("res://simulation/scripts/ui/RabbitHutchIcon.gd"),
	"domestication_pen": preload("res://simulation/scripts/ui/DomesticationPenIcon.gd"),
	"stable": preload("res://simulation/scripts/ui/StableIcon.gd"),
	"chicken_coop": preload("res://simulation/scripts/ui/ChickenCoopIcon.gd"),
	# Piccolo granaio (2026-11-15): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"small_granary": preload("res://simulation/scripts/ui/SmallGranaryIcon.gd"),
	# Forno d'argilla (2026-11-15): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"clay_oven": preload("res://simulation/scripts/ui/ClayOvenIcon.gd"),
	# Appezzamento (2026-11-15): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"field_plot": preload("res://simulation/scripts/ui/FieldPlotIcon.gd"),
	# Filatoio (2026-11-15, segnaposto): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"spinning_hut": preload("res://simulation/scripts/ui/SpinningHutIcon.gd"),
	# Capanna del capo villaggio (2026-12-08): vista di fronte, come le altre capanne.
	"chief_hut": preload("res://simulation/scripts/ui/ChiefHutIcon.gd"),
	# Capanna del contadino (2026-11-15): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"farmer_hut": preload("res://simulation/scripts/ui/FarmerHutIcon.gd"),
	# Orto delle prove (2026-11-15): lo stesso disegno della mappa (PlaceholderBuildingShapes).
	"trial_garden": preload("res://simulation/scripts/ui/TrialGardenIcon.gd"),
	# Campo con capanno (2026-11-15): lo stesso disegno della mappa (FieldShape).
	"field": preload("res://simulation/scripts/ui/FieldIcon.gd"),
	# Prato da foraggio (2026-12-02): lo stesso disegno della mappa (FieldShape.draw_type).
	"hay_meadow": preload("res://simulation/scripts/ui/HayMeadowIcon.gd"),
	# Macerie (2026-10-10, richiesta utente — crollo): stesso disegno della mappa (PlaceholderBuildingShapes).
	"rubble": preload("res://simulation/scripts/ui/RubbleIcon.gd"),
	# Ceppo dell'insegnamento (2026-10-16, richiesta utente): stesso disegno della mappa (PlaceholderBuildingShapes).
	"teaching_stump": preload("res://simulation/scripts/ui/TeachingStumpIcon.gd"),
	# Roccia dipinta (2026-12-13, richiesta utente): masso con i segni d'ocra (PaintedRockShape.draw_icon).
	"painted_rock": preload("res://simulation/scripts/ui/PaintedRockIcon.gd"),
	# Fossa dei rifiuti (2026-10-18, richiesta utente): stesso disegno della mappa (PlaceholderBuildingShapes).
	"waste_pit": preload("res://simulation/scripts/ui/WastePitIcon.gd"),
}


# Icone-EMOJI per l'effetto "lampeggio comando" (2026-09-11, richiesta utente — generalizzazione di
# GameScene._spawn_pickup_command_effect, prima solo per PickUpAction/"✋" hardcoded: "fai comparire
# un'icona lampeggiante quando parte l'azione... dovremmo avere un file dove indichiamo tutte le
# icone e le pesca da lì" — questo file esiste già per risorse/edifici, stesso principio esteso qui
# a un terzo dominio). Chiave = stringa libera scelta DAL CHIAMANTE che spawna l'effetto (oggi
# sempre GameScene, al momento in cui un comando viene impartito — vedi sotto), NON da un campo su
# Action: un primo tentativo (stesso giorno) legava l'icona ad Action.command_icon_key/un segnale
# `activated` emesso quando lo STEP DI LAVORO diventava attivo (cioè dopo il Walk, quando l'individuo
# arrivava) — SCARTATO su feedback utente: "il martello deve comparire quando parte la task, non
# quando arriva il pipottino dopo il walk... anche per haul service la manina appare subito... credo
# serva coerenza". Rimossi Action.command_icon_key/activated (Action.gd, SetupSiteAction.gd/
# ClearAction.gd/BuildAction.gd tornati al comportamento base) — il lampeggio ora scatta SEMPRE nello
# STESSO istante per ogni comando, "pickup" e "build" incluso: subito quando il comando viene dato
# (right-click di assegnazione), mai quando l'individuo arriva a destinazione.
#
# "🔨" per "build" — STESSO glifo già in uso in BuildBar.main_row per l'azione UI "apri il menu
# costruzione" (vedi la nota su BUILDING_ICONS sopra: quello è un dominio diverso, un glifo di
# azione UI non un tipo di edificio — qui invece è proprio il dominio giusto, nessuna duplicazione
# concettuale). UNA sola chiave per l'intera Build Task (non una per step, come nel tentativo
# scartato): il lampeggio spara una volta sola all'assegnazione, non differenzia più i quattro step
# interni (Walk/SetupSite/Clear/Build) — coerente con "pickup" sotto, che lampeggia una volta sola
# per l'intera haul_resource.

# "transport" (2026-09-12, richiesta utente — lampeggio sulla destinazione della Transport Task,
# "come accade per la build, e per la pick up task... metti un altro simbolo di scarico, non so se
# una carriola sia possibile") — nessuna carriola in Unicode standard (🛒/🧺 leggono come
# spesa/bucato, non trasporto merci; 🚚 è un veicolo, sproporzionato per un individuo a piedi): "📦"
# (pacco) scelto perché legge chiaramente come "consegna/scarico merce" restando coerente in scala
# con ✋/🔨 sopra, senza somigliare a nessuno dei due.
# "task_rejected" (2026-09-13, richiesta utente — bugfix: l'icona di comando compariva comunque
# anche quando HumanIndividual.assign_task rifiutava l'assegnazione, es. INFANT/vincolo di Task —
# il player vedeva "manina"/"martelletto" per una Task che non sarebbe mai partita) — "❌" ha già un
# colore nativo rosso nella maggior parte dei font emoji, nessun modulate custom necessario, stesso
# principio "colori nativi dell'emoji" già dichiarato per pickup/build/transport in
# GameScene._spawn_command_blink_effect.
const COMMAND_ICONS := {
	"pickup": "✋",
	"build": "🔨",
	"transport": "📦",
	# "produce" (2026-09-23, richiesta utente — Produce Task): icona provvisoria.
	"produce": "⚒️",
	"demolish": "🧨",
	# "gate" (2026-12-05, ordine di aprire o chiudere un cancello): la porta, lampeggia sul cancello al comando.
	"gate": "🚪",
	# "rite" (2026-10-02, task Rite): sulla mappa vale l'icona disegnata (COMMAND_ICON_NODES, CommandMoonIcon); questa
	# emoji resta solo per le righe del popup di scelta del rito (interfaccia, non mappa).
	"rite": "🌙",
	# "star_vigil" (2026-10-29, Veglia delle stelle): sulla mappa le tre stelle disegnate (CommandStarsIcon).
	"star_vigil": "✨",
	# "lesson" (2026-10-17, lezione al Ceppo dell'insegnamento): sulla mappa il ceppo disegnato (CommandLessonIcon).
	"lesson": "📜",
	# "banquet" (2026-10-17, banchetto sullo Spiazzo delle feste): un cosciotto, al comando e a inizio festa (la stessa icona,
	# come la luna dei riti religiosi). Solo emoji, nessuna icona disegnata: GameScene usa questa quando manca in
	# COMMAND_ICON_NODES.
	"banquet": "🍖",
	# "drink" (2026-10-30, sete — ThirstService): sulla mappa la goccia disegnata (CommandDropIcon); questa per l'interfaccia.
	"drink": "💧",
	# "council" (2026-10-26, consiglio degli anziani al Cerchio del consiglio): sulla mappa l'anello disegnato
	# (CommandCouncilIcon).
	"council": "🗣",
	# Esiti delle riunioni politiche (2026-10-26, lite del gran consiglio): disegnate (CommandCouncilSuccessIcon/QuarrelIcon).
	"council_success": "✅",
	"council_quarrel": "⚡",
	# Mostrati in forze (2026-12-12): sopra la fila degli schierati.
	"show_force": "⚔️",
	"rally": "🚩",
	# Acclamazione del nuovo capo alla sua Capanna (2026-12-13, ChiefProcessionService).
	"chief_acclaim": "🙌",
	# "bury" (2026-10-07, sepoltura — prima usava la luna del rito): sulla mappa vale l'icona disegnata (CommandSkullIcon).
	"bury": "💀",
	# "cut" (2026-10-04, task Cut): sulla mappa vale l'icona disegnata (CommandAxeIcon); questa per le righe del popup.
	"cut": "🪓",
	# "quarry" (2026-10-05, task Quarry): sulla mappa vale l'icona disegnata (CommandPickaxeIcon); questa per le righe del popup.
	"quarry": "⛏️",
	# "fish" (2026-10-31, pesca): sulla mappa vale l'icona disegnata (CommandFishIcon); questa per le righe del popup.
	"fish": "🎣",
	# "heal" (2026-10-25, cura dei malati allettati): solo emoji, nessuna icona disegnata.
	"heal": "🩹",
	# "trap" (2026-11-07, lavoro "Piazza trappola"): emoji provvisoria.
	"trap": "🪤",
	# Semina (2026-11-15, orto delle prove e campi).
	"sow": "🌱",
	"reap": "🌾",
	# "mow" (2026-11-29, Falcia): lo stesso falcetto della Mietitura.
	"mow": "🌾",
	# Rizollatura del campo (2026-11-15): sulla mappa il piccone disegnato.
	"retill": "⛏️",
	"task_rejected": "❌",
}


# "" se resource_name non ha ancora un'icona registrata — il chiamante decide il fallback (es.
# l'iniziale maiuscola del nome, vedi HumanIndividualInfoPanel), questa funzione non lo impone.
static func get_resource_icon(resource_name: String) -> String:
	return RESOURCE_ICONS.get(resource_name, "")


# null se resource_name non ha un'icona disegnata registrata né un'immagine in ICON_TEXTURE_DIR — il
# chiamante prova prima questa (icona vera), poi get_resource_icon sopra (emoji), poi il proprio fallback
# testuale, in quest'ordine (vedi HumanIndividualInfoPanel._update_carried_resource_box e
# BuildingInfoPanel._build_storage_slot, gli stessi tre livelli in entrambi). Istanza NUOVA ad ogni
# chiamata (vedi commento su RESOURCE_ICON_NODES sopra) — mai cachata qui. Precedenza (2026-10-04, richiesta
# utente): l'immagine in ICON_TEXTURE_DIR, se c'è, vince sull'icona disegnata, che resta il ripiego.
static func get_resource_icon_node(resource_name: String) -> Control:
	var texture_node := get_icon_texture_node(resource_name)
	if texture_node != null:
		return texture_node
	if RESOURCE_ICON_NODES.has(resource_name):
		return RESOURCE_ICON_NODES[resource_name].new()
	# Vestiario (2026-10-11, richiesta utente): ogni capo senza icona propria usa l'icona generica del suo slot.
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules != null and rules.category == SecondaryResourceTypes.Category.APPAREL:
		var apparel_icon := ApparelIcon.new()
		apparel_icon.resource_name = resource_name
		return apparel_icon
	return null


# true se get_resource_icon_node darebbe un'icona disegnata (non un'immagine): senza crearla (2026-12-07, BakedIcon).
static func has_drawn_resource_icon(resource_name: String) -> bool:
	if RESOURCE_ICON_NODES.has(resource_name):
		return true
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules != null and rules.category == SecondaryResourceTypes.Category.APPAREL


# "" se building_type_name non ha ancora un'icona emoji qui (es. "pebble_circle", che ne ha una
# DISEGNATA invece — vedi get_building_icon_node sotto, chiamante che deve provare entrambe segue
# lo stesso ordine "icona vera poi emoji" già descritto sopra per get_resource_icon_node/
# get_resource_icon) — il chiamante decide il fallback, questa funzione non lo impone.
static func get_building_icon(building_type_name: String) -> String:
	return BUILDING_ICONS.get(building_type_name, "")


# Icone FISSE delle categorie della barra Costruzioni (2026-11-07, richiesta utente — prima l'icona era l'ultimo edificio
# costruibile della categoria e cambiava a ogni scoperta). Diverse dalle icone degli edifici. Chiave: BuildingTypes.Category.
const BUILDING_CATEGORY_ICONS := {
	BuildingTypes.Category.RESIDENTIAL: "🏠",
	BuildingTypes.Category.STORAGE: "🫙",
	BuildingTypes.Category.PRODUCTION: "⚙️",
	BuildingTypes.Category.CULTURAL: "🎓",
	BuildingTypes.Category.RECREATIONAL: "🥁",
	BuildingTypes.Category.RELIGIOUS: "✨",
	BuildingTypes.Category.POLITICAL: "👑",
	BuildingTypes.Category.MILITARY: "⚔️",
	BuildingTypes.Category.MOVEMENT: "🛤️",
	BuildingTypes.Category.OTHER: "➕",
	BuildingTypes.Category.HUSBANDRY: "🐑",
	BuildingTypes.Category.AGRICULTURE: "🌾",
}


static func get_building_category_icon(category: int) -> String:
	return BUILDING_CATEGORY_ICONS.get(category, "")


# null se building_type_name non ha un'icona disegnata registrata — stesso identico comportamento/
# stesso principio "istanza NUOVA ad ogni chiamata, mai cachata" di get_resource_icon_node sopra.
static func get_building_icon_node(building_type_name: String) -> Control:
	if not BUILDING_ICON_NODES.has(building_type_name):
		return null
	return BUILDING_ICON_NODES[building_type_name].new()


# Icona dell'edificio in un riquadro quadrato di lato `side` (2026-10-03 — destinazione della caccia, dialog della caccia
# a zone e barra dei comandi): quella disegnata se c'è (get_building_icon_node), altrimenti l'emoji. Ignora il mouse.
static func build_building_icon_box(building_type_name: String, side: float) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(side, side)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_node := get_building_icon_node(building_type_name)
	if icon_node != null:
		icon_node.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon_node)
	else:
		var label := Label.new()
		label.text = get_building_icon(building_type_name)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.add_child(label)
	return box


# "" se command_icon_key non ha un'icona registrata — il chiamante (GameScene._spawn_command_blink_
# effect) tratta "" come "nessun effetto", mai un fallback testuale come per le altre due famiglie
# sopra.
static func get_command_icon(command_icon_key: String) -> String:
	return COMMAND_ICONS.get(command_icon_key, "")


# Icone di comando DISEGNATE (2026-09-26, richiesta utente — mirino della caccia): stesso ruolo di
# COMMAND_ICONS sopra (lampeggiano sul bersaglio quando si impartisce il comando), per i comandi che
# nessun emoji rende bene. A differenza delle icone di risorse/edifici (Control a tutto slot) sono
# Node2D centrati sul bersaglio. GameScene._spawn_command_icon prova prima queste, poi COMMAND_ICONS.
# Dal 2026-09-26 (richiesta utente) OGNI comando ha qui la propria icona disegnata, ed è la regola per
# i comandi futuri: se un disegno non convince si ridisegna, non si torna all'emoji. Le emoji di
# COMMAND_ICONS restano solo come rete di sicurezza per una chiave senza icona (non dovrebbe capitare).
const COMMAND_ICON_NODES := {
	"hunt": preload("res://simulation/scripts/ui/CrosshairIcon.gd"),
	"pickup": preload("res://simulation/scripts/ui/CommandHandIcon.gd"),
	"build": preload("res://simulation/scripts/ui/CommandHammerIcon.gd"),
	"transport": preload("res://simulation/scripts/ui/CommandBoxIcon.gd"),
	"produce": preload("res://simulation/scripts/ui/CommandProduceIcon.gd"),
	# "butcher" (2026-09-26, richiesta utente — macellazione): coltello, vedi CommandKnifeIcon.gd.
	"butcher": preload("res://simulation/scripts/ui/CommandKnifeIcon.gd"),
	# "demolish" (2026-09-27, richiesta utente — Demolish Task): dal 2026-10-07 la dinamite del bottone "Demolisci"
	# (CommandDynamiteIcon.gd), non più il piccone, che resta a "quarry".
	"demolish": preload("res://simulation/scripts/ui/CommandDynamiteIcon.gd"),
	# "clear_rubble" (2026-10-10, sgombero delle macerie): la pala, vedi CommandShovelIcon.gd.
	"clear_rubble": preload("res://simulation/scripts/ui/CommandShovelIcon.gd"),
	# "rite" (2026-10-02, task Rite): falce di luna, vedi CommandMoonIcon.gd.
	"rite": preload("res://simulation/scripts/ui/CommandMoonIcon.gd"),
	# "star_vigil" (2026-10-29): tre stelle, vedi CommandStarsIcon.gd.
	"star_vigil": preload("res://simulation/scripts/ui/CommandStarsIcon.gd"),
	# "lesson" (2026-10-17): il ceppo dell'insegnamento, vedi CommandLessonIcon.gd.
	"lesson": preload("res://simulation/scripts/ui/CommandLessonIcon.gd"),
	# "council" (2026-10-26): anello di pietre con tre teste, vedi CommandCouncilIcon.gd.
	"council": preload("res://simulation/scripts/ui/CommandCouncilIcon.gd"),
	# Esiti delle riunioni politiche (2026-10-26): anello con spunta verde / teste scostate e saetta rossa.
	"council_success": preload("res://simulation/scripts/ui/CommandCouncilSuccessIcon.gd"),
	"council_quarrel": preload("res://simulation/scripts/ui/CommandCouncilQuarrelIcon.gd"),
	# "bury" (2026-10-07, sepoltura): teschio, vedi CommandSkullIcon.gd.
	"bury": preload("res://simulation/scripts/ui/CommandSkullIcon.gd"),
	# "cut" (2026-10-04, task Cut): accetta, vedi CommandAxeIcon.gd.
	"cut": preload("res://simulation/scripts/ui/CommandAxeIcon.gd"),
	# "quarry" (2026-10-05, task Quarry): piccone, lo stesso disegno della demolizione (CommandPickaxeIcon.gd).
	"quarry": preload("res://simulation/scripts/ui/CommandPickaxeIcon.gd"),
	# "sow" / "reap" (2026-11-15, Semina e Mietitura della lista): germoglio e falcetto di selce.
	"sow": preload("res://simulation/scripts/ui/CommandSproutIcon.gd"),
	"reap": preload("res://simulation/scripts/ui/CommandSickleIcon.gd"),
	"mow": preload("res://simulation/scripts/ui/CommandSickleIcon.gd"),
	# "retill" (2026-11-15, Rizollatura del campo): il piccone, come la cava.
	"retill": preload("res://simulation/scripts/ui/CommandPickaxeIcon.gd"),
	# "fish" (2026-10-31, pesca): pesciolino all'amo, vedi CommandFishIcon.gd.
	"fish": preload("res://simulation/scripts/ui/CommandFishIcon.gd"),
	# "drink" (2026-10-30, sete): goccia, vedi CommandDropIcon.gd; sopra la testa di chi beve (HumanIndividualView).
	"drink": preload("res://simulation/scripts/ui/CommandDropIcon.gd"),
	"task_rejected": preload("res://simulation/scripts/ui/CommandRejectedIcon.gd"),
}


# null se command_icon_key non ha un'icona disegnata — istanza NUOVA a ogni chiamata, mai cachata,
# stesso principio di get_resource_icon_node.
static func get_command_icon_node(command_icon_key: String) -> Node2D:
	if not COMMAND_ICON_NODES.has(command_icon_key):
		return null
	return COMMAND_ICON_NODES[command_icon_key].new()


# Icona di un bottone della barra dei comandi (2026-09-27, work areas passo 3b): la stessa icona disegnata del comando
# (COMMAND_ICON_NODES), dentro un Control che la centra e la adatta al bottone (CommandButtonIcon).
static func get_command_button_icon_node(command_icon_key: String) -> Control:
	return CommandButtonIcon.new(command_icon_key)


# Nome leggibile per resource_name — chiave tr() "carried_resource_tooltip_<resource_name>" (2026-
# 09-09, promossa qui da HumanIndividualInfoPanel._display_name_for_resource, che la duplicava:
# ORA anche BuildingInfoPanel/griglia slot magazzino la consulta per il proprio tooltip, un solo
# posto invece di due copie identiche — coerente col principio "registro centrale" di questo file).
# Stesso principio "chiave grezza, mai testo già tradotto" di BuildingRules.building_name/Idea.
# display_name, con fallback all'iniziale maiuscola di resource_name se la chiave non esiste ancora
# (nessuna traduzione trovata -> stesso idioma già usato altrove nel progetto per rilevarlo, es.
# Idea.gd) — così una risorsa futura senza voce qui mostra comunque qualcosa di leggibile invece
# della chiave grezza.
#
# TranslationServer.translate(), non tr() (bugfix: "Cannot call non-static function tr() from the
# static function" — tr() è un metodo di Object/Node, richiede un'istanza; TranslationServer è il
# singleton globale che tr() stesso richiama sotto il cofano, chiamabile ovunque senza self,
# stesso identico risultato/stesso identico fallback "ritorna la chiave se non trovata").
# Nome leggibile di una pianta (2026-10-05, punto unico per l'elenco del taglio e il titolo del pannello della pianta):
# nome del sottotipo, chiave tr() "plant_name_<tipo>_<sottotipo>" ("Albero da ghiande", "Conifera"); senza sottotipo
# noto (ceppo, pianta morta) o senza traduzione, il nome del tipo ("vegetation_type_<tipo>": "Albero"/"Arbusto").
static func get_plant_display_name(object_type: GameTypes.WorldObjectType, subtype_name: String) -> String:
	var type_name: String = GameTypes.WorldObjectType.keys()[object_type].to_lower()
	if subtype_name != "":
		var name_key := "plant_name_%s_%s" % [type_name, subtype_name]
		var translated := TranslationServer.translate(name_key)
		if translated != name_key:
			return translated
	return TranslationServer.translate("vegetation_type_%s" % type_name)


# Genere grammaticale del nome di get_plant_display_name ("m"/"f", chiave tr() "plant_name_<tipo>_<sottotipo>_gender"),
# per concordare la fascia d'età; "m" se non c'è.
static func get_plant_name_gender(object_type: GameTypes.WorldObjectType, subtype_name: String) -> String:
	var gender_key := "plant_name_%s_%s_gender" % [GameTypes.WorldObjectType.keys()[object_type].to_lower(), subtype_name]
	var gender := TranslationServer.translate(gender_key)
	return "m" if gender == gender_key or subtype_name == "" else gender


static func get_resource_display_name(resource_name: String) -> String:
	var key := "carried_resource_tooltip_%s" % resource_name
	var translated := TranslationServer.translate(key)
	if translated != key:
		return translated
	return resource_name.capitalize()


# Tinta stabile per lo stesso resource_name ad ogni chiamata (mai randf() puro, stesso principio
# "hash della stringa -> risultato stabile" già in uso altrove nel progetto, es. MicroCellRenderer.
# _is_shrub_fruit_bearing) — promossa qui (2026-09-09) da HumanIndividualInfoPanel.
# _placeholder_color_for_resource, che la duplicava: ORA anche BuildingInfoPanel/griglia slot
# magazzino la consulta, un solo posto invece di due copie identiche. Saturazione/valore fissi,
# solo l'hue varia per distinguere una risorsa dall'altra a colpo d'occhio — stessa risorsa =
# stesso colore ovunque nella UI (zaino individuo, slot magazzino, ...).
static func get_resource_color(resource_name: String) -> Color:
	var hue: float = float(resource_name.hash() % 360) / 360.0
	return Color.from_hsv(hue, 0.55, 0.8)


# Icone-IMMAGINE fornite dall'utente (2026-09-09, richiesta utente — "vorrei provare a metterlo
# come icona... se funziona provo poi con altre, senza fartele rifare ogni volta da codice"):
# convenzione per nome file, NESSUN Dictionary da aggiornare per ogni nuova icona. Un file
# res://simulation/assets/icons/<nome>.<estensione> — dove <nome> è la stessa chiave già in uso
# altrove in questo file (building_type_name per gli edifici, secondary_resource_name per le
# risorse: i due domini non si sovrappongono mai nei nomi usati oggi) — viene rilevato e preferito
# automaticamente al posto dell'icona disegnata a mano/emoji esistente. get_icon_texture_node
# ritorna null se il file non esiste ANCORA per quel nome: il chiamante allora ricade sulla propria
# icona esistente (stesso pattern a cascata di get_resource_icon_node/get_resource_icon sopra), MAI
# un errore/crash per un nome senza immagine.
const ICON_TEXTURE_DIR := "res://simulation/assets/icons/"
const ICON_TEXTURE_EXTENSIONS := ["png", "jpg", "jpeg", "webp"]


# Texture dell'immagine di `name` in ICON_TEXTURE_DIR, null se non c'è (2026-10-04). Ricordata per nome,
# anche l'assenza: la chiamano anche i _draw della mappa (DepositStorageIcons.draw_icon), più volte per
# fotogramma, e non devono ricontrollare il disco ogni volta.
static var _icon_texture_cache: Dictionary = {}


static func get_icon_texture(name: String) -> Texture2D:
	if _icon_texture_cache.has(name):
		return _icon_texture_cache[name]
	var texture: Texture2D = null
	var path := _find_icon_texture_path(name)
	if path != "":
		texture = load(path) as Texture2D
	_icon_texture_cache[name] = texture
	return texture


static func _find_icon_texture_path(name: String) -> String:
	for extension in ICON_TEXTURE_EXTENSIONS:
		var path := "%s%s.%s" % [ICON_TEXTURE_DIR, name, extension]
		if ResourceLoader.exists(path):
			return path
	return ""


# load(), non preload(): il path è costruito da <nome> a runtime (non una stringa letterale), e
# soprattutto il file potrebbe non esistere affatto per la maggior parte dei nomi — preload()
# richiederebbe che OGNI possibile nome avesse già un file al momento della compilazione dello
# script, l'opposto della convenzione "aggiungi un file quando vuoi" voluta qui. Istanza NUOVA ad
# ogni chiamata (stesso principio di get_resource_icon_node), STRETCH_MODE keep_aspect_centered
# per non deformare l'immagine qualunque sia la sua proporzione originale, mouse_filter=IGNORE
# stesso motivo di PebbleCircleIcon/PebbleIcon/StickIcon (i click devono raggiungere il Button sotto).
static func get_icon_texture_node(name: String) -> Control:
	var texture := get_icon_texture(name)
	if texture == null:
		return null
	var texture_rect := TextureRect.new()
	texture_rect.texture = texture
	# EXPAND_IGNORE_SIZE (2026-10-04): la dimensione minima non è quella dell'immagine — il riquadro
	# (ancorato a tutto lo slot dal chiamante) decide la misura e il pannello non si allarga mai.
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return texture_rect
