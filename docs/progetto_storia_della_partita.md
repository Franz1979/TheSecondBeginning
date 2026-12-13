# Storia della partita — proposta a passi (2026-12-09)

Un pannello che racconta i fatti importanti della partita, con data e protagonisti: fondazione, prime volte,
razzie, incendi, morti importanti, capi del villaggio. Non è una scheda delle statistiche: le statistiche
sono numeri e grafici ("come va?"), la storia è un elenco di fatti ("cosa è successo?").

## Dove

- **Pulsante 📜 "Storia"** nella barra in basso (`GameInfoPanel.secondary_actions_bar`), accanto a 📊
  Statistiche. È l'interfaccia definitiva, non uno strumento di debug.
- Si apre come le Statistiche: una finestra che blocca, collegata a `_on_blocking_dialog_visibility_changed`.

## Regola d'oro: cosa entra

Entra solo ciò che si racconterebbe a voce: **prime volte, fatti rari, morti, cambi di capo**. Le cose che
capitano spesso non entrano mai, così la storia non diventa un secondo registro degli avvisi.
Più o meno da 2 a 10 righe per anno di gioco.

## Passo 1 — Dati e servizio (niente interfaccia)

- In `GameData`:
  - `chronicle: Array[Dictionary]`: le voci, in ordine.
  - `chronicle_firsts: Dictionary`: chiavi delle "prime volte" già scritte (es. `"building:hut"`), per non
    scriverle due volte.
- Ogni voce usa solo tipi JSON e si salva così com'è:
  - `"year"` e `"day"`
  - `"category"`: villaggio / capi / guerra / disastri / persone / visite / scoperte
  - `"key"`: una chiave `tr()`
  - `"params"`: nomi **già scritti come testo al momento del fatto** (chi muore oggi domani non c'è più,
    quindi non basta un id)
  - `"pos"`: microcella o macrocella, se c'è, per centrare la telecamera
  - `"village_id"`
  - `"ref"`: facoltativo, ad esempio il `party_id` della banda per ritrovarne i dettagli
- `ChronicleService` (statico e senza stato, come `StatisticsSnapshotService`) offre:
  - `record(game_data, category, key, params, pos, village_id, ref)`
  - `record_first(game_data, first_key, ...)`: scrive solo se `first_key` non è ancora in `chronicle_firsts`
- Salvataggio: `GameSaveService` e `GameLoadService` insieme; al caricamento `.get(key, [])` e `.get(key, {})`,
  così i salvataggi vecchi partono con la storia vuota.
- **Si prova così:** nessuna differenza visibile. Il salvataggio e il caricamento continuano a funzionare.

## Passo 2 — Pannello e pulsante

- `ChroniclePanel` (`.gd` e `.tscn`) va in una cartella sua, `gameplay/chronicle/`, come `gameplay/statistics/`.
- Elenco dal più recente al più vecchio, con un'intestazione per anno ("Anno 12") e righe col giorno e il testo.
- Filtri a icone per categoria in alto, tutti accesi all'inizio.
- Il clic su una riga con `pos` chiude il pannello e centra la telecamera (come gli avvisi cliccabili).
- Con la storia vuota appare una frase tipo "Ancora nessuna storia da raccontare".
- Il pannello si ridisegna solo quando cambia il numero di voci, come la firma di `MilitaryPanel`.
- **Si prova così:** si apre, si chiude, mostra la scritta della storia vuota. Con una voce di prova messa a
  mano da DebugBar, il clic centra la telecamera.

## Passo 3 — Primi agganci

Si agganciano gli avvenimenti della **tabella qui sotto** approvati dall'utente. Ognuno è una riga scritta nel punto
in cui il fatto già succede, mai in un giro periodico. Unica eccezione sono le morti raggruppate, che si contano
a fine anno.

## Tabella degli avvenimenti (decisa dall'utente il 2026-12-12)

**Morti:** la causa e i numeri restano nella scheda Mortalità delle Statistiche. Nella storia entrano solo le righe
M5-M7 e i nomi di chi muore in una razzia, come dettaglio della razzia.

Legenda della colonna "Nel gioco": **c'è** = il fatto esiste già, si aggancia e basta; **in parte** = esiste, ma
manca un pezzo; **futuro** = la meccanica non c'è ancora.

### Macro (in grande)

| # | Avvenimento | Quando entra | Dettagli nella riga | Nel gioco |
|---|---|---|---|---|
| G1 | Fondazione del villaggio | una volta | nome del popolo, numero dei fondatori | c'è |
| G2 | Idea scoperta | ogni idea | nome dell'idea, chi l'ha pensata | c'è |
| G3 | Primo edificio di un tipo completato | solo il primo per tipo | tipo di edificio | c'è |
| G4 | Prima elezione del capo | solo la prima (le altre: M1) | nome del capo, come è stato eletto | c'è |
| G5 | Specie addomesticata | ogni specie nuova | specie | c'è |
| G6 | Primo raccolto di una coltura | solo il primo per coltura | coltura | c'è |
| G7 | Traguardi di popolazione (25, 50, 100, 200) | una volta per soglia | numero raggiunto | c'è (si calcola) |
| G8 | Anno nero: la stessa causa uccide almeno il 10% della popolazione (al posto di M5, mai tutte e due) | ogni volta | causa, numero di morti | c'è (a fine anno) |
| G9 | Cambio d'era | ogni volta | era nuova | futuro |
| G10 | Scelta o cambio di una tradizione | ogni volta | tradizione e scelta, quella che sostituisce | c'è la scelta (Guida del villaggio, alla prima elezione); il cambio col gran consiglio è futuro |
| G11 | Primo rito di ogni tipo: assemblea, consiglio degli anziani, banchetto, lezione orale, veglia delle stelle, funerale, rito di memoria, rito semplice | solo il primo per tipo, poi mai | chi lo guida (lezione, funerale, memoria: anche di chi) | c'è |
| G12 | Prima razzia (subita o respinta) | solo la prima (le altre: M2, M3) | uomini della banda, bottino o come è stata respinta, nomi dei rapiti e degli uccisi | c'è |
| G13 | Nome dato al villaggio (battesimo) | una volta per villaggio | nome scelto | c'è (`VillageService.name_village`) |

### Micro (in piccolo)

| # | Avvenimento | Quando entra | Dettagli nella riga | Nel gioco |
|---|---|---|---|---|
| M1 | Elezione di un nuovo capo (dalla seconda in poi) | ogni volta | nome del capo nuovo e di quello che sostituisce | c'è |
| M2 | Razzia subita | dalla seconda razzia in poi | uomini della banda, bottino, nomi dei rapiti e degli uccisi | c'è |
| M3 | Razzia respinta (dalle mura o in battaglia) | dalla seconda razzia in poi | come è stata respinta, perdite | c'è |
| M4 | Banda andata in pace o pagata | ogni volta | uomini, cosa è stato pagato | c'è |
| M5 | Più morti per la stessa causa nello stesso anno (≥ 3) | a fine anno | causa, numero | c'è (a fine anno) |
| M6 | Morte del decano o di un maestro (regole ferree, vedi sotto) | ogni volta | nome, età o skill | c'è |
| M7 | Abitante ucciso da un lupo | ogni volta | nome | c'è |
| M8 | Incendio di un edificio | ogni volta | edificio, se è andato distrutto | c'è |
| M9 | Arrivo di una famiglia | solo la prima | numero delle persone, nome del capofamiglia | c'è |
| M10 | Visita del mercante | solo la prima | cosa è stato comprato o venduto | c'è |

**Tolti:** fine del mandato del capo (non esiste, il capo viene solo sostituito: vedi M1), calo della popolazione
sotto una soglia, prima nascita, prima cucciolata.

### Regole di M6 (decise 2026-12-12)

- decano: muore la persona **più anziana del villaggio** e ha **almeno 70 anni**;
- maestro: muore chi è **il migliore del villaggio in una skill** e ha quella skill **almeno a 500** (su 1000);
- al massimo **una riga M6 per anno**: se nello stesso anno muoiono un decano e un maestro, entra solo il primo.

## Passo 4 — Cronologia dei capi (quando c'è il capo villaggio)

- In `GameData`, `chief_terms: Array[Dictionary]`, con un mandato per voce:
  - nome del capo
  - `village_id`
  - anno e giorno di inizio
  - come è stato eletto (prima assemblea, successione, ...)
  - anno e giorno di fine
  - motivo della fine (morte, sfiducia, ...)
- Nel pannello c'è una sezione o scheda "Capi": l'elenco dei mandati con la durata. Ogni inizio e ogni fine
  scrivono anche una riga nella storia (categoria Capi).
- Si fa insieme all'elezione e alla prima assemblea del capo villaggio, non prima. Per ora basta che la
  categoria "Capi" sia prevista nei filtri, anche se resta vuota.

## Passo 4b — Scheda Tradizioni (quando ci saranno le tradizioni)

- La scheda Tradizioni del pannello Storia (già presente, vuota dal 2026-12-10) elenca le tradizioni del villaggio:
  quelle in vigore in alto, con l'anno in cui sono state scelte, e sotto quelle abbandonate, con l'anno del cambio.
- Si sceglie o si cambia una tradizione solo col gran consiglio (meccanica futura). Ogni scelta o cambio scrive anche
  una riga macro nella Cronologia (riga G10 della tabella).
- Attenzione al nome: oggi "Tradizioni" è anche la scheda delle Statistiche coi punti tradizione degli edifici
  (l'ex Influenze). Quando arrivano le tradizioni scelte, una delle due andrà rinominata.

## Passo 5 — Più avanti (da decidere)

- Traguardi della popolazione (10, 25, 50, 100 abitanti), i primi a raggiungere una skill alta.
- Il nome del villaggio, appena esisterà, nell'intestazione.
- Una lettura "da libro" a fine partita o all'export, con le stesse voci in forma più narrativa.
- Il filtro per villaggio quando ce ne saranno più di uno.

## Domande aperte

1. **Quali morti entrano?** Decisa 2026-12-09: vedi la nota sulle morti nella tabella.
2. **Le prime volte valgono per villaggio o per partita?** Proposta: per partita adesso, per villaggio
   quando ci saranno più villaggi.
3. **Testi:** una frase breve e asciutta ("Anno 12, giorno 40 — I razziatori sono stati respinti dalle mura")
   o un tono più da cronaca ("Nell'anno 12 una banda di sei uomini si infranse contro la palizzata")?
