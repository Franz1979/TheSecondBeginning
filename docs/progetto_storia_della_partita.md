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

## Tabella degli avvenimenti (da approvare, 2026-12-09)

**Regola:**
- **Macro** (in grande): cambia la direzione del villaggio, c'è un prima e un dopo.
- **Micro** (in piccolo): notevole, ma può ripetersi senza cambiare niente.
- **La prima volta** di qualcosa che si ripete è sempre macro. Le volte successive sono micro oppure non entrano.

**Morti:** la causa e i numeri restano nella scheda Mortalità delle Statistiche. Nella storia entrano solo le morti
raggruppate (righe 12 e 19), quelle di persone particolari (righe 5, 20 e 23) e i nomi di chi muore in una razzia, come
dettaglio della razzia.

Legenda della colonna "Nel gioco": **c'è** = il fatto esiste già, si aggancia e basta; **in parte** = esiste, ma
manca un pezzo; **futuro** = la meccanica non c'è ancora.

### Macro

| # | Avvenimento | Prima volta | Volte dopo | Dettagli nella riga | Nel gioco |
|---|---|---|---|---|---|
| 1 | Fondazione del villaggio | macro | — (una sola) | nome del popolo, numero dei fondatori | c'è |
| 2 | Idea scoperta | macro | macro (ogni idea) | nome dell'idea, chi l'ha pensata | c'è |
| 3 | Primo edificio di un tipo completato | macro | niente | tipo di edificio | c'è |
| 4 | Elezione del capo | macro | macro (ogni elezione) | nome del capo, come è stato eletto | in parte (rito `chief_election`) |
| 5 | Fine del mandato del capo (morte, sfiducia) | macro | macro | nome, anni di mandato, motivo | futuro |
| 6 | Razzia subita | macro | macro | uomini della banda, bottino, nomi dei rapiti e degli uccisi | c'è |
| 7 | Razzia respinta (dalle mura o in battaglia) | macro | macro | come è stata respinta, perdite da una parte e dall'altra | c'è |
| 8 | Specie addomesticata | macro | macro (ogni specie nuova) | specie | c'è |
| 9 | Primo raccolto di una coltura | macro | niente | coltura | c'è |
| 10 | Traguardi di popolazione (25, 50, 100, 200) | macro | — (una per soglia) | numero raggiunto | c'è (si calcola) |
| 11 | Calo della popolazione sotto una soglia raggiunta prima | macro | macro | numero, causa principale dell'anno | c'è (si calcola) |
| 12 | Anno nero: morti per la stessa causa ≥ 10% della popolazione | macro | macro | causa, numero di morti | c'è (a fine anno) |
| 13 | Cambio d'era | macro | macro | era nuova | futuro |

### Prime volte dei riti (poi non entrano)

| # | Avvenimento | Prima volta | Volte dopo | Dettagli nella riga | Nel gioco |
|---|---|---|---|---|---|
| 14a | Prima assemblea del villaggio | macro | niente | — | c'è |
| 14b | Primo consiglio degli anziani | macro | niente | — | c'è |
| 14c | Primo banchetto | macro | niente | — | c'è |
| 14d | Prima lezione orale | macro | niente | chi insegna | c'è |
| 14e | Prima veglia delle stelle | macro | niente | — | c'è |
| 14f | Primo funerale | macro | niente | chi è stato sepolto | c'è |
| 14g | Primo rito di memoria | macro | niente | chi è stato ricordato | c'è |
| 14h | Primo rito semplice | macro | niente | — | c'è |

### Micro

| # | Avvenimento | Prima volta | Volte dopo | Dettagli nella riga | Nel gioco |
|---|---|---|---|---|---|
| 15 | Arrivo di una famiglia | macro | micro | numero delle persone, nome del capofamiglia | c'è |
| 16 | Visita del mercante | macro | micro | cosa è stato comprato o venduto | c'è |
| 17 | Banda che se ne va in pace o viene pagata | macro (prima banda) | micro | uomini, cosa è stato pagato | c'è |
| 18 | Incendio di un edificio | macro | micro | edificio, se è andato distrutto | c'è |
| 19 | Più morti per la stessa causa nello stesso anno (≥ 3, sotto la soglia dell'anno nero) | micro | micro | causa, numero | c'è (a fine anno) |
| 20 | Morte del decano o di chi ha una skill altissima | micro | micro | nome, età o skill | c'è |
| 21 | Prima nascita nel villaggio | macro | niente | nome del neonato e dei genitori | c'è |
| 22 | Prima cucciolata di una specie | micro | niente | specie | c'è |
| 23 | Abitante ucciso da un lupo | micro | micro | nome | c'è |

### Domande per la tabella

1. **Riga 2, le idee:** sono tante. Restano tutte macro, o macro solo quelle che sbloccano un edificio o una
   meccanica, e micro le altre?
2. **Riga 12, l'anno nero:** la soglia del 10% della popolazione va bene?
3. **Riga 19:** la soglia di 3 morti per la stessa causa va bene?
4. **Riga 20, "skill altissima":** proposta ≥ 80.

La scheda militare resta com'è: `band_history` tiene i dettagli, la storia ne tiene una riga per banda.
Un domani il clic su quella riga potrà aprire la scheda militare su quella banda.

- **Si prova così:** una partita nuova dove succedono alcune di queste cose, poi si controlla che le righe
  ci siano, una sola volta ciascuna, e che sopravvivano a salvataggio e caricamento.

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
