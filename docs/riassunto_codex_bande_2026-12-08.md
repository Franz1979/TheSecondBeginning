# Riassunto per il Codex: bande di stranieri, razzia, scontro (2026-12-08)

Cose decise e fatte nel gioco, da passare al progetto del Codex. Oggi il Codex non ha niente sulle bande. Le opere
difensive (voce e pagine wiki di vallo, palizzata e cancello) dicono ancora "nessuno attacca il villaggio" / "nessun
effetto difensivo oggi": non è più vero.
Ancora da fare nel gioco, quindi da non descrivere come attivo: il capo villaggio ("Offriamo di meno", "Alle armi",
"Mostrati in forze").

## 1. Arrivo della banda
- **Probabilità annua per abitanti**: meno di 20 → 0%; 20-29 → 10%; 30-49 → 15%; 50-74 → 20%; 75-99 → 25%;
  100 e più → 30%.
- **Condizioni**: serve un centro del villaggio. Le bande sono una categoria propria: dopo una visita la probabilità è
  ×0, poi ×0,2 / 0,4 / 0,6 / 0,8 negli anni seguenti.
- **Uomini**: giovani, nella prima metà della fascia fertile maschile. Il numero va dal 50% al 100% degli adulti
  fertili e maturi del villaggio (gli anziani non contano), da 3 a 20. Salute 5000 a testa.
- **Armi**: una a testa. Pesi di base: lancia di legno 40, lancia con punta di pietra 25, arco 15 (col mazzo di
  frecce), accetta rudimentale 15, coltello di pietra 5.
  - Solo armi che il villaggio ha o sa fabbricare, più un minimo per epoca: nel Paleolitico lancia di legno e
    coltello, nel Neolitico tutte e cinque.
  - Con il 25% di probabilità si aggiunge, con peso 8, la più debole delle armi che il villaggio non conosce.
  - Ogni banda moltiplica ciascun peso per un numero a caso tra 0,3 e 2, così le bande sono diverse tra loro.
- **Fame**: tirata all'arrivo, fissa. Probabilità di ben nutriti / affamati / disperati:

  | Stagione | Ben nutriti | Affamati | Disperati |
  |---|---|---|---|
  | Primavera | 40% | 45% | 15% |
  | Estate | 60% | 35% | 5% |
  | Autunno | 65% | 30% | 5% |
  | Inverno | 20% | 50% | 30% |

- **Indole**: Pacifici 25%, Né pacifici né bellicosi 50%, Bellicosi 25%.
- **Forza**: somma della potenza d'attacco delle armi; per l'arco conta la freccia, 15. Per il villaggio contano i
  difensori (adulti fertili, maturi e anziani), che prendono le armi del villaggio dalla più forte in giù; chi resta
  senza vale 1. Il rapporto banda/villaggio dà: sotto 0,7 → più deboli (−1); da 0,7 a 1,3 → pari (0); sopra 1,3 → più
  forti (+1).
- **Atteggiamento** (all'arrivo) = forza + fame (0 / +1 / +2) + indole (−1 / 0 / +1).
  - Fasce: −1 o meno → Curiosi, 0-1 → Sospettosi, 2 o più → Ostili.
  - Dove si fermano, dal bordo del villaggio: curiosi a 4 microcelle, sospettosi a 8, ostili a 6 schierati più
    stretti.
  - Rifiutare la richiesta vale +1.
- **Sosta**: da 2 a 3 giorni, con un avviso marrone all'arrivo e la finestra della banda al clic. Nessuno della gente
  sta entro 5 microcelle da un loro uomo, e i lavori dentro quella zona non vengono assegnati.

## 2. Parlaci (dopo l'idea "Difesa del villaggio", scoperta con la prima razzia subita)
- **Chi va**: l'adulto più vicino a mani vuote, sazio (almeno 5 giorni di provviste) e riposato (almeno metà della
  stamina).
- **Tempi**: la chiacchierata dura 1 ora di gioco. La banda aspetta chi deve venire al massimo 5 giorni, e dopo la
  richiesta aspetta la risposta almeno mezza giornata.
- **Richiesta** = uomini × 40 × frazione per la fame (0,5 / 0,8 / 1) × quota per l'atteggiamento (40% / 50% / 60%),
  +15% se bellicosi. Chi ha fame chiede prima il cibo, chi è sazio prima le cose di valore. Solo ciò che il villaggio
  ha in magazzino.
- **Accettiamo**: 10 giorni per consegnare, con un avviso a metà tempo. Se si consegna tutto se ne vanno in pace;
  altrimenti si tengono quanto consegnato e fanno la razzia intera.
- **Rifiutiamo**: atteggiamento +1.
- **Offriamo di meno**: serve il capo villaggio, non ancora attivo.

## 3. Razzia (decisione dell'utente: a fine sosta la banda attacca sempre, salvo pace pagata)
L'atteggiamento non decide se c'è la razzia, ma quanto è dura.
- **Bersagli**: fino a 3 edifici, i più vicini con qualcosa da prendere. Ci corrono a ×1,6 il passo di marcia.
- **Bottino**:
  - Carico a testa per fame: ben nutriti 20 di spazio (1 ora per riempirlo), affamati 32 (1,6 ore), disperati 40
    (2 ore).
  - Chi ha fame prende prima il cibo; i sazi prima pelli, vestiti, attrezzi e medicine. Dentro ogni gruppo, prima ciò
    che vale di più per spazio. Mai materie prime.
  - Fuga a ×1,6 a mani vuote, fino a ×1 a carico pieno. Il bottino sparisce con la banda.
- **La gente del villaggio**:
  - Chi vede un razziatore entro 10 microcelle scappa lontano, mai in casa: lancia un urlo di panico e molla il
    carico.
  - Gli armati invece attaccano (vedi Scontro).
  - Dopo la razzia nessuno va entro 10 microcelle dalla banda finché è sulla mappa.
- **Incendi** a razzia riuscita:
  - Curiosi: nessuno.
  - Sospettosi: ogni edificio razziato con probabilità 1/3.
  - Ostili: da 1 a 2 edifici, i più grossi.
  - Sospettosi e ostili: anche gli edifici con animali entro 5 microcelle, ciascuno con probabilità 1/3.
  - Gli edifici non infiammabili non bruciano mai. Il fuoco è quello degli incendi normali.
- **Rapimenti**:
  - **Chi viene preso**: chi è entro 3 microcelle da un razziatore senza rapito.
  - **Quanti al massimo**: curiosi nessuno, sospettosi il 25% degli uomini della banda, ostili il 50% (almeno 1).
  - **Chi preferiscono**: donne nella prima metà dell'età fertile, poi ragazzi, bambini e uomini giovani. Mai
    neonati, adulti maturi o anziani.
  - **Lotta del rapito**: un adulto fertile, non malato e sopra il 40% di salute lotta per un quarto di giorno. Se
    nessuno, abitante o cane, attacca il suo rapitore viene portato via. Con aiuto la lotta continua: se il rapitore
    cade o scappa ferito il rapito è libero; se lui scende sotto il 40%, o nessuno lo aiuta più, viene portato via.
    Bambini e ragazzi vengono presi subito.
  - **Quando è perso**: quando la banda esce dalla mappa il rapito è perso (morte "rapito", senza corpo). Niente
    riscatto.
- **Mura**:
  - **Scelta del varco**: se il resto del bottino sta dietro le mura la banda sceglie il varco più rapido, contando
    cammino e lavoro; cancelli aperti, brecce e macerie compresi.
  - **Vallo**: si scavalca in 3 ore.
  - **Cancello e palizzata**: si sfondano fino a Danneggiati (sotto il 30% di Integrità), che è la breccia; poi si
    passa piano, uno alla volta. Vallo e palizzata attaccati valgono come un'unica cinta.
  - **Danno all'ora per uomo** = 10 × attrezzo (accetta 2, altre armi 1, mani nude 0,5) × 100 / (100 + Difesa).
    Lavorano al massimo 4 uomini. Esempio: una palizzata (Integrità 400, Difesa 200) richiede circa 10,5 ore con 4
    accette e circa 21 ore con 4 lance.
  - **Pazienza** = ore per fame (6 / 12 / 24) × uomini / 6. Ogni caduto davanti al varco toglie un quarto della
    pazienza rimasta.
  - **Rinuncia**: "Razzia respinta dalle mura", a mani vuote.
  - **Dopo**: mura Danneggiate e macerie si attraversano piano, per tutti. Un cancello sfondato non si apre né si
    chiude più.
- **Esperienza militare del villaggio**: cresce solo con gli avvenimenti, mai con gli edifici.
  - Razzia subita: +10.
  - Respinta dalle mura: +8.
  - Razzia con combattimento: +15, al posto del +10.
  - Respinta combattendo, a mani vuote e senza rapiti: +20.
  - La prima razzia subita fa scoprire l'idea "Difesa del villaggio".

## 4. Scontro (livello non organizzato, senza capo)
- **Chi combatte**: adulti fertili o maturi, non malati né rapiti, sopra il 40% di salute, con già in cintura un'arma
  da corpo a corpo o un arco con frecce. Nessuno va a prendere armi apposta.
- **Entrata**: si attacca un razziatore entro 10 microcelle. Ha la precedenza chi tiene un nostro che lotta.
- **Limiti a contatto**: al massimo 3 dei nostri sullo stesso razziatore (gli arcieri non contano). I razziatori liberi
  si uniscono entro 5 microcelle, al massimo 3 su uno.
- **Inferiorità**: i nemici armati (non feriti, senza rapito) superano gli alleati di almeno 2.
  - Prima di entrare si contano entro 10 microcelle: in inferiorità non si attacca e si scappa, senza colpi alle
    spalle.
  - Durante lo scontro si contano entro 5 microcelle: in inferiorità ci si volta e si scappa, con colpi alle spalle e
    inseguimento.
  - I razziatori non scappano per inferiorità, e chi lotta col rapitore neanche.
- **Il colpo**:
  - Probabilità di colpire = mira × skill Militare × salute di chi colpisce × difesa del bersaglio, tra 5% e 95%.
    - Mira = maneggevolezza / (maneggevolezza + 10).
    - Skill Militare: da ×1 a ×1,5.
    - Salute: da ×0,6 a ×1.
    - Difesa = 20 / (20 + difesa).
  - Danno = attacco × un numero a caso tra 0,5 e 1,5.
  - Tre modi: scambio conteso, colpo di fianco (o freccia), colpo alle spalle senza difesa.
- **Ritmo**: un giro di colpi ogni 1/16 di giorno.
- **Armi in guerra** (maneggevolezza / attacco / difesa):

  | Arma | Maneggevolezza | Attacco | Difesa |
  |---|---|---|---|
  | Mani nude | 4 | 150 | 1 |
  | Coltello di pietra | 8 | 500 | 2 |
  | Morso del cane | 10 | 800 | 12 (8 contro le frecce) |
  | Arco + freccia | 8 | 900 | — |
  | Lancia di legno | 10 | 1000 | 4 |
  | Accetta rudimentale | 6 | 1300 | 2 |
  | Lancia con punta di pietra | 9 | 1400 | 4 |

  Da lontano tira solo l'arco: l'arciere si tiene tra 3 e 6 microcelle. Tutto il resto, lance comprese, è solo
  corpo a corpo.
- **Fuga e inseguimento**:
  - Sotto il 40% di salute ci si volta: colpi alle spalle da ciascun avversario a portata.
  - Il razziatore che si volta molla il rapito e torna al campo.
  - Chi è più veloce insegue, per al massimo 1/8 di giorno o 10 microcelle.
  - Le ferite rallentano: ×0,6 sotto il 40%, ×0,3 sotto il 20%.
- **Ferite**:
  - Chi resta sotto il 20% per 1 giorno muore; l'unguento di erbe ferma il conto per quel giorno.
  - La ferita da battaglia arriva con almeno 1000 di danno subito in tutto, o finendo a letto.
  - Il razziatore morto lascia a terra il corpo e un mucchio con l'arma, le frecce e il bottino.
- **Skill Militare**: +1 per scontro, +1 per colpo a segno, +5 per uccisione.
- **Cani**:
  - Salute 2000. Abbaiano ai razziatori entro 15 microcelle, ogni 2 ore.
  - Ordine in cui scelgono il bersaglio:
    1. segue la sua persona contro il suo razziatore;
    2. aiuta l'abitante che combatte entro 10 microcelle;
    3. aiuta il cane che combatte entro 10;
    4. morde chi porta via un rapito entro 10;
    5. si difende entro 3.
  - Fino a 5 tra abitanti e cani sullo stesso razziatore; contro un cane al massimo 3 razziatori.
  - Sotto il 40% scappano al magazzino.
  - Restano nello scontro anche se l'abitante che aiutavano scappa (decisione dell'utente).
