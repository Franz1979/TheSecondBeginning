# Progetto: ruoli, mestieri di famiglia ed edifici di mestiere

Proposta del 2026-12-14, nata dalla discussione sulla seconda era. Niente codice ancora: questo documento fissa il modello e i passi per attuarlo. È una modifica molto grossa: tocca l'assegnazione dei lavori, le famiglie, le case e il salvataggio. Si fa **un passo alla volta**, con una prova in partita dopo ogni passo.

---

## 1. Il modello in breve

1. **Il capo fissa le quote**: "nel villaggio voglio 10 agricoltori, 6 vasai, 8 allevatori…". Chi resta fuori dalle quote è **factotum**.
2. **I ruoli si scelgono in automatico**: per ogni quota vengono presi i più bravi nella skill del mestiere. Il giocatore non sceglie le persone, sceglie i numeri.
3. **Il mestiere è della famiglia**: genitori e figli non sposati che vivono con loro condividono il mestiere. I ragazzi lavorano nel mestiere di casa e ne fanno crescere la skill lavorando.
4. **Le nuove coppie nascono factotum**, anche se vengono da famiglie con un mestiere. Quando si libera un posto in una quota, i factotum concorrono e vince il più bravo. Il figlio cresciuto nei campi tende a vincere da solo, senza nessuna regola di eredità.
5. **Chi ha un ruolo lavora in ciclo, senza passare dal cerchio**: prende il lavoro del suo mestiere dove si trova. Se il suo mestiere non ha lavoro, fa il factotum.
   - **Chi ha un ruolo non segue le priorità dell'assegnatore**: fa sempre prima il suo mestiere. Le priorità della bacheca (modo di priorità, ordine personalizzato) valgono solo per i factotum, e per chi ha un ruolo solo quando, senza lavoro del suo mestiere, fa il factotum.
   - Le priorità del giocatore, per chi ha un ruolo, sono le **quote**: per avere più gente sui campi si alza la quota degli agricoltori, non la priorità del tipo di lavoro.
   - Restano prima di tutto, come oggi, i bisogni (fame, sete, sonno, salute) e le chiamate che non passano dalla bacheca (allarme, riti con convocazione). Da decidere: i tipi "sempre per primi" della bacheca (oggi la trattativa coi mercanti) riguardano anche chi ha un ruolo o solo i factotum?
6. **Il factotum fa come oggi**: va al cerchio e prende un lavoro dalla bacheca. Più avanti un **direttore lavori** potrà girare per il villaggio e assegnare i lavori mobili.
7. **Gli edifici di mestiere** (casa colonica, allevamento avanzato, frutteto…) arrivano con idee successive ai ruoli. Funzionano **solo** con chi ha quel mestiere e fanno **anche da casa** per la famiglia assegnata.
   - Gli agricoltori che non hanno una casa colonica sono **freelance**: lavorano sui campi normali e possono aiutare nelle case coloniche se ci sono posti di lavoro scoperti.
8. **Niente priorità**: a distribuire le persone ci pensano i massimi di lavoratori per edificio o campo (esistono già per i campi).
9. **Riassegnazione per efficienza**: una volta l'anno, se un'altra famiglia dello stesso mestiere coprirebbe un edificio di mestiere **chiaramente** meglio, la casa passa a lei e la famiglia uscente va in una hut normale.

### Chi può lavorare dove

| Chi | Edificio di mestiere | Campo / lavoro normale del mestiere | Bacheca |
|---|---|---|---|
| Famiglia **con posto** (vive nell'edificio) | sì | solo se a casa non c'è lavoro | solo se non c'è lavoro del mestiere |
| Ruolo **freelance** | se ci sono posti scoperti | sì | solo se non c'è lavoro del mestiere |
| **Factotum** | mai | sì, dalla bacheca | sì |

### Ordine di scelta di chi si libera

1. Bisogni (fame, sete, sonno, salute): come oggi.
2. Il proprio edificio di mestiere, se la famiglia ne ha uno e lì c'è lavoro.
3. Il lavoro del proprio mestiere altrove (campi normali, cantieri…).
4. Factotum: il cerchio e la bacheca.
5. Svago e riposo.

---

## 2. Cosa c'è oggi nel codice (punti di aggancio)

- **Persona libera**: `HumanIndividualActionService.resolve_idle_individual` (`gameplay/services/HumanIndividualActionService.gd`). Fa nell'ordine: bisogni → coda personale → carico orfano → catena dello stesso lavoro (`JobBoardService.try_chain_same_kind`) → riponi travois e attrezzi → presa al cerchio (`try_take_job`) oppure viaggio al cerchio (`try_seek_job`) → svago.
  - Il ciclo del ruolo si inserisce **subito dopo la catena e prima del viaggio al cerchio**.
- **Bacheca**: `JobBoardService` (`pick_job`, `find_takeable_jobs`, `take_job`), riempita da `GameScene._collect_job_board_jobs` con i provider in `gameplay/jobs/scripts/providers/`.
  - I lavori hanno un **tipo** (`build`, `cultivate`, `produce`, `gather`, `hunt`, `fish`, `husbandry`, `transport`, `pile`, `cut`, `quarry`, `mow`, `repair`, `heal`, `trap`, `butcher`…).
  - Un mestiere sarà **un elenco di tipi di lavoro** (più, dove serve, l'edificio).
- **Catena dello stesso lavoro**: `try_chain_same_kind` prende già un lavoro dalla lista **senza passare dal cerchio**. Il ciclo del ruolo può usare lo stesso meccanismo (`job_taker` con un filtro sui tipi del mestiere) invece di inventarne uno nuovo.
- **Massimi di lavoratori**:
  - `open_slots` dei lavori (cantieri, macellazione);
  - `CropWorkerLimitService` per campi, orti e prati (limite per edificio o generale, scheda Agricoltura).
- **Ruoli già presenti**: nessun campo "ruolo" sulla persona.
  - Il capo è in `Village.chief_individual_id`.
  - Il coordinatore è temporaneo (il primo in fila).
  - L'idea `role_assignment` esiste solo come dato (`human/data/ideas/role_assignment.tres`, prerequisiti capo villaggio e gestione del magazzino); nessuno script la legge.
- **Famiglie**: `FamilyNucleusService.compute_nuclei` **ricalcola** i nuclei ogni volta da `partner_id`, `mother_id` e `father_id`; i nuclei **non sono salvati**.
  - Quindi il mestiere va salvato **sulla persona** (`HumanIndividual.role_id`) e tenuto uguale dentro il nucleo dalle regole, non su un oggetto "famiglia".
- **Coppie**: `HumanCouplingIndividualService.form_couples`. È il punto dove la nuova coppia diventa factotum.
- **Case**: `AssignHouseService.assign_pending_residents`, che fa quattro giri: case del capo, case per nucleo, case comuni, case per ospiti.
  - Le case di mestiere saranno un **quinto giro**, tra la casa del capo e le case per nucleo, sullo stampo di `_assign_chief_houses`.
- **Ragazzi**: lavorano dalla fascia TEENAGER, prendono lavori dalla bacheca, la skill cresce facendo i lavori (`TaskCompletionEffectService`).
- **Anziani**: lavorano fino alla morte. Correggo una cosa che avevo detto: **le fasce d'età non riducono la velocità di lavoro**, riducono solo la stamina massima (`HumanRules.stamina_multiplier_by_age`: ragazzo 0.4, anziano 0.5). Quindi una famiglia di anziani rende meno perché si riposa di più, non perché lavora più piano. Per il confronto di efficienza basta, ma conviene saperlo.
- **Idee**: gli edifici chiedono un'idea con `BuildingRules.required_idea_id` / `also_required_idea_id`. Un edificio di mestiere chiederà anche un ruolo con un campo nuovo (`required_role_id`).

---

## 3. Passi per attuarlo

Ogni passo si prova in partita prima del successivo. Dopo i passi 2 e 4 conviene committare.

### Passo 1 — Mestieri, quote e scelta automatica (solo etichette)

- Regole dei mestieri come dati (`RoleRules`, un `.tres` per mestiere): id, nome, skill di riferimento, tipi di lavoro coperti, idea richiesta.
  - Primi mestieri, solo su lavori che esistono già: **agricoltore** (`cultivate`, `mow`), **costruttore** (`build`, `upgrade`, `repair`, `demolish`), **raccoglitore** (`gather`), **cacciatore** (`hunt`, `trap`), **pescatore** (`fish`), **artigiano** (`produce`), **allevatore** (`husbandry`), **cavatore e boscaiolo** (`quarry`, `cut`). L'elenco esatto è da decidere insieme.
- `HumanIndividual.role_id` (vuoto = factotum), salvato e caricato.
- Quote in `GameData` (mestiere → numero), salvate e caricate.
- Pannello delle quote, sbloccato dall'idea `role_assignment` (dove metterlo è da decidere: scheda del capo o pannello del magazzino).
- Scelta automatica: per ogni mestiere i nuclei con gli adulti più bravi, finché la quota non è coperta. Il ruolo vale per tutto il nucleo (genitori e figli non sposati in età da lavoro).
- **Il comportamento non cambia ancora**: il ruolo si vede solo nella scheda dell'abitante.
- **Prova**: sblocchi l'idea, metti le quote, controlli che le famiglie scelte siano quelle giuste e che il ruolo resti dopo un salvataggio e un caricamento.

### Passo 2 — Il ciclo del ruolo e il factotum

- In `resolve_idle_individual`, dopo la catena: chi ha un ruolo cerca un lavoro dei tipi del suo mestiere **senza andare al cerchio** (stesso `job_taker` della catena, con il filtro sui tipi).
- Tra i lavori del suo mestiere sceglie senza le priorità della bacheca (il più vicino o il più adatto, da decidere): le priorità valgono solo per i factotum.
- Se non trova niente, va al cerchio come factotum, cioè come oggi, e lì segue le priorità come tutti i factotum.
- I massimi di lavoratori restano quelli di oggi (`open_slots`, limite dei campi).
- **Prova**: gli agricoltori vanno dritti ai campi, i factotum continuano a passare dal cerchio, nessun lavoro resta scoperto. Si confrontano i viaggi al cerchio prima e dopo.

### Passo 3 — Ragazzi nel mestiere e nuove coppie

- I ragazzi di una famiglia con un mestiere fanno i lavori di quel mestiere (ciclo del passo 2), e la skill cresce da sola.
- In `form_couples`: la nuova coppia esce dal mestiere e diventa factotum.
- Concorso ai posti: quando una quota è scoperta (morte, coppia uscita, quota alzata), il posto va al nucleo di factotum più bravo. Il controllo si fa al momento giusto, non in un giro periodico.
- **Prova**: un figlio di agricoltori si sposa, diventa factotum e, appena si libera un posto, rientra agricoltore.

### Passo 4 — Primo edificio di mestiere: la casa colonica

- `BuildingRules.required_role_id` e `is_role_dwelling` (fa anche da casa).
- I lavori della casa colonica vanno solo a chi ha quel ruolo: prima la famiglia che ci abita, poi i freelance fino al massimo. Mai i factotum.
- `AssignHouseService`: giro nuovo delle case di mestiere (famiglia del mestiere più efficiente, che lascia la sua hut).
- Idea: Agricoltura avanzata con i ruoli tra i prerequisiti. Casa colonica con 4 campi, modelli 2D e 3D (il 3D da far rivedere prima di agganciarlo).
- **Prova**: costruisci la casa colonica, la famiglia trasloca, lavora i suoi campi, i freelance aiutano nel picco del raccolto, i factotum non entrano.

### Passo 5 — Riassegnazione annuale per efficienza

- Una volta l'anno, per ogni edificio di mestiere: si confronta la famiglia che ci abita con le famiglie freelance dello stesso mestiere.
- Si riassegna solo con una **differenza netta**, da fissare con una soglia.
- La famiglia uscente va in una hut libera.
- **Prova**: una famiglia invecchiata o rimasta in due lascia la casa a una famiglia giovane; nessun trasloco avanti e indietro.

### Dopo (fuori da questo progetto)

- Direttore lavori: assegna i lavori mobili girando per il villaggio.
- Altri edifici di mestiere: allevamento avanzato (mungitura, tosatura), frutteti, orticoltura, silvicoltura, Casa delle tavolette (scrittura).

---

## 4. Punti ancora aperti

1. **Le quote contano persone o famiglie?** La proposta è contare le persone (gli adulti che lavorano); una famiglia entra intera, quindi la quota può sforare di qualche unità.
2. **Elenco dei mestieri** del passo 1 e tipi di lavoro di ciascuno. Va deciso anche dove va il trasporto (`transport`, `pile`): oggi è il lavoro più comune ed è naturale lasciarlo ai factotum o a chiunque sia libero.
3. **Dove sta il pannello delle quote.**
4. **Famiglia che lascia la casa senza una hut libera**: resta finché non se ne libera una? Riparo di fortuna?
5. **Soglia della "differenza netta"** per la riassegnazione, e come misurare l'efficienza di una famiglia (somma della skill degli adulti, stamina, numero di lavoratori).
6. **Coordinatore**: oggi è il primo in fila al cerchio. Con i ruoli resta così (tra i factotum) o diventa il direttore lavori?
7. **Tra più lavori del suo mestiere, chi ha un ruolo quale sceglie?** Il più vicino, oppure lo stesso criterio "più adatto" della bacheca ma limitato ai suoi tipi.
8. **Tipi "sempre per primi"** (trattativa coi mercanti): anche per chi ha un ruolo, o solo per i factotum?
9. **Famiglie miste già esistenti** al momento dello sblocco: il nucleo prende il mestiere dell'adulto più bravo.
