# Test in-vivo di JPacman

Documentazione dei test di `InVivoLiveGameSuite`, in
`jpacman-framework/src/test/java/nl/tudelft/jpacman/invivo/InVivoLiveGameSuite.java`.

La suite **legge soltanto lo stato reale**: non esegue mosse e non crea copie del livello. Le regole
sulle mosse sono controllate sulla mossa successiva dei fantasmi, le uniche unità che possono dirla in
anticipo con `nextMove()`.

| Test | Regola verificata | Su chi | Stato |
|---|---|---|---|
| [`nonSuMuro`](#nonsumuro) | Nessuna unità sta su un muro | Tutte le unità | Attivo |
| [`neiLimiti`](#neilimiti) | Ogni unità è sulla griglia e registrata nella sua casella | Tutte le unità | Attivo |
| [`mangiaPuntino`](#mangiapuntino) | Il tile del giocatore non contiene puntini | Giocatore | Attivo, ridotto |
| [`conservazione`](#conservazione) | Rimasti + mangiati = totale | Giocatore e puntini | Attivo |
| [`muroDavanti`](#murodavanti) | La mossa successiva non punta a un muro | Fantasmi | Attivo, regola nuova |
| [`spostamentoLimitato`](#spostamentolimitato) | La mossa successiva porta a un solo tile | Fantasmi | Attivo |
| [`wrapTunnel`](#wraptunnel) | Uscendo da un lato si arriva dall'altro, sulla stessa riga | Fantasmi | Attivo |
| [`allineamentoCorridoio`](#allineamentocorridoio) | Nessun offset perpendicolare al moto | Nessuno | Sempre saltato |
| [`nessunDoppioConteggio`](#nessundoppioconteggio) | Restare su un tile non cambia i conti | Nessuno | Sempre saltato |

`fantasmaRaggiunge` non c'è più: doveva simulare l'inseguimento, cosa impossibile senza eseguire mosse. Vedi
[Cosa non viene più verificato](#cosa-non-viene-piu-verificato).

## Come viene eseguita la suite

GROUCHO chiama `runAll(Context)` all'inizio del metodo agganciato: `Game.move` nella sessione `gioco`,
`Level.move` nella sessione `fantasmi`. In entrambe la suite controlla tutte le unità.

Ogni test stampa una riga `[InvivoSuite] <ESITO> <test> - <dettaglio>`:

| Esito | Significato |
|---|---|
| `PASS` | La regola è stata verificata e vale |
| `SKIP` | **Non è stato controllato nulla** |
| `FAIL` | La regola è violata, oppure il test ha lanciato un'eccezione |

Un `FAIL` non interrompe gli altri test. Con il parametro `mosse`, la shell stampa alla fine i conteggi per ogni test.

### La mossa successiva

`nextMove()` viene chiesta una sola volta per fantasma a ogni sessione, e i tre test che la usano guardano lo
stesso valore. Questo conta perché la risposta può essere casuale. Va tenuto presente che:

- **Non viene eseguita:** i test controllano dove porta la mossa, non cosa succede quando avviene.
- **Non è per forza quella reale:** il thread del fantasma fa un calcolo proprio, in un momento diverso.
- **Inky non sempre viene interrogato:** se la distanza tra Blinky e il punto a 2 tile davanti al giocatore supera 8
  (`INKY_MAX_DISTANCE`), Inky viene escluso per quella sessione, perché il suo calcolo cresce in modo esponenziale e
  durante la sessione il gioco resterebbe fermo. In 2 esecuzioni è stato interrogato in 34 sessioni su 62.
- **Pac-Man non ha una mossa successiva:** dipende dal tasto premuto.

## Test sullo stato attuale

### `nonSuMuro`

**Regola di partenza:** `maze[tile(pacman)] != WALL`, per Pac-Man e fantasmi.

**Come funziona:** per ogni unità controlla che `getSquare().isAccessibleTo(unit)` sia vero. Nel gioco solo i muri
rispondono `false`.

**Esiti:**
- `PASS`: stampa il numero di unità.
- `FAIL`: per esempio `Player su un muro in (0,0)`.
- Non può dare `SKIP`.

**Limiti:** se un muro rispondesse per errore `true`, il test non se ne accorgerebbe.

### `neiLimiti`

**Regola di partenza:** `0 ≤ x < W`, `0 ≤ y < H`, per Pac-Man e fantasmi.

**Come funziona:** per ogni unità:
1. Cerca la sua casella sulla board. Se non la trova, l'unità è fuori dalla griglia.
2. Controlla che la casella la elenchi tra gli occupanti. Questo controllo è un'aggiunta alla regola di
   partenza, per scoprire uno stato incoerente.

Giocatore e fantasmi vengono letti dai campi privati di `Level`, così un'unità persa non sfugge al controllo.

**Esiti:**
- `PASS`: stampa il numero di unità.
- `FAIL`: per esempio `Player su una casella fuori dalla griglia`.
- Non può dare `SKIP`.

### `mangiaPuntino`

**Regola di partenza:** tile con puntino ⇒ dopo il tick il tile è vuoto, puntini −1, punteggio +10.

**Come funziona:** controlla che nel tile attuale del giocatore non ci sia un puntino. Un tile in cui è entrato
deve essere già stato svuotato.

**Esiti:**
- `PASS`: per esempio `tile (11,15) vuoto`.
- `FAIL`: per esempio `puntino non mangiato nel tile del giocatore (11,15)`.
- Non può dare `SKIP`.

**Limiti:**
- Controlla il risultato di una mossa già avvenuta, non l'effetto della mossa in sé.
- La parte su puntini −1 e punteggio +10 è coperta solo in forma aggregata da `conservazione`.
- Per i fantasmi non controlla nulla: senza eseguire la mossa non si può vedere che lascino il puntino al suo
  posto. Se ne mangiassero uno, lo segnalerebbe `conservazione`.

### `conservazione`

**Regola di partenza:** rimasti + mangiati == totale.

**Come funziona:**
1. Alla prima sessione su un livello fissa il totale: rimasti + punteggio / 10.
2. A ogni sessione calcola `remainingPellets() + score / 10` e lo confronta con il totale.

Trova sia un puntino sparito senza punti sia punti arrivati senza puntino.

**Esiti:**
- `PASS`: per esempio `175 + 3 = 178`.
- `FAIL`: per esempio `rimasti 178 + mangiati 1 != totale 178`.
- Non può dare `SKIP`.

**Limiti:**
- Alla prima sessione passa per forza, perché il totale nasce dagli stessi valori.
- Un difetto precedente alla prima sessione entra nel totale. Con `p` bassa o con LSH la prima sessione può arrivare tardi.
- Vale solo finché i punti arrivano soltanto dai puntini.

## Test sulla mossa successiva dei fantasmi

Senza fantasmi sulla mappa, o se nessuno ha una mossa, questi tre test danno `SKIP`.

### `muroDavanti`

**Sostituisce `muroFermo`.** La regola di partenza, muro davanti ⇒ resta fermo, non si può verificare senza eseguire
la mossa. Questo test controlla invece una regola diversa: un fantasma non dovrebbe scegliere una mossa contro un muro.

**Come funziona:** per ogni fantasma controlla che la casella indicata da `nextMove()` sia accessibile.

**Esiti:**
- `PASS`: stampa il numero di fantasmi interrogati.
- `FAIL`: per esempio `Clyde in (7,5) sceglie SOUTH verso il muro in (7,6)`.

**Un `FAIL` qui è atteso:** Clyde, quando è vicino al giocatore, va nella direzione opposta senza controllare se c'è un muro
(`Clyde.java:108`). Il test l'ha trovato 4 volte in 202 sessioni: il fantasma spreca la mossa e resta fermo. Il gioco non
si rompe, ma è una delle cause dei fantasmi fermi che avevi notato. Il test continuerà a fallire finché Clyde non sarà corretto.

### `spostamentoLimitato`

**Regola di partenza:** spostamento per tick limitato. La riga ricevuta era tronca dopo `Δpos`, quindi il limite di un tile è
una mia interpretazione.

**Come funziona:** per ogni fantasma calcola la distanza tra la sua casella e quella indicata da `nextMove()`, contando il
passaggio da un bordo all'altro come un passo. Deve valere 1.

**Esiti:**
- `PASS`: stampa il numero di fantasmi interrogati.
- `FAIL`: per esempio `Fixed verso EAST da (1,1) arriverebbe a 8 tile, in (5,5)`.

**Limiti:** verifica i collegamenti tra le caselle, non cosa fa `Level.move`. Un difetto in `Level.move`, per esempio un salto di
due tile, non verrebbe trovato.

### `wrapTunnel`

**Regola di partenza:** uscendo a sinistra si ricompare a destra, sulla stessa riga, se si è nel tunnel.

**Come funziona:** per ogni fantasma in colonna 0 con mossa `WEST`, o nell'ultima colonna con mossa `EAST`, controlla che la
casella di arrivo sia nella colonna opposta e sulla stessa riga.

**Esiti:**
- `PASS`: stampa il numero di attraversamenti.
- `SKIP`: nessun fantasma sta per uscire dal bordo.
- `FAIL`: per esempio `Fixed uscendo da (0,9) verso WEST arriverebbe in (1,9)`.

**Limiti:** si attiva molto di rado: ha dato `SKIP` in tutte le 202 sessioni reali, quindi nel gioco non è mai stato esercitato. Ne
ho provato il `PASS` e il `FAIL` solo con un fantasma di prova. Non controlla il giocatore né il bordo alto e basso.

## Test sempre saltati

Danno sempre `SKIP` e restano nella suite perché il riepilogo mostri che queste regole non sono verificate.

### `allineamentoCorridoio`

**Regola di partenza:** fuori dagli incroci, l'offset sull'asse perpendicolare al moto è 0.

**Motivo:** in JPacman le unità passano da un tile all'altro in un colpo solo, quindi non esiste un offset.

### `nessunDoppioConteggio`

**Regola di partenza:** restare sullo stesso tile per più tick non cambia né puntini né punteggio.

**Motivo:** per restare su un tile bisogna eseguire una mossa contro un muro, e la suite non esegue mosse.

**Copertura parziale:** se un punteggio venisse contato due volte, lo segnalerebbe `conservazione` alla sessione successiva.

## Cosa non viene più verificato

La versione precedente eseguiva le mosse su una copia del livello. Senza copie si perdono queste verifiche:

| Regola | Situazione attuale |
|---|---|
| Contro un muro l'unità resta ferma | Non verificata. `muroDavanti` controlla un'altra regola |
| Una mossa eseguita sposta di un tile | Solo i collegamenti tra caselle, solo per i fantasmi |
| Mangiare dà esattamente +10 e −1 puntino | Solo il totale, con `conservazione` |
| Un fantasma non mangia i puntini | Solo in modo indiretto, con `conservazione` |
| Restare su un tile non cambia i conti | Solo in modo indiretto, con `conservazione` |
| Un fantasma raggiunge il giocatore fermo | Non verificata |
| Regole sulle mosse di Pac-Man | Non verificate, Pac-Man non ha una mossa successiva |

## Risultati e costi

### Esiti osservati

Dati di 5 esecuzioni con i fantasmi e `p=1`, 3 in `fantasmi` e 2 in `gioco`, per un totale di 202 sessioni, con il limite su Inky
ancora a 12:

| Test | PASS | SKIP | FAIL |
|---|---:|---:|---:|
| `nonSuMuro` | 202 | 0 | 0 |
| `neiLimiti` | 202 | 0 | 0 |
| `mangiaPuntino` | 202 | 0 | 0 |
| `conservazione` | 202 | 0 | 0 |
| `muroDavanti` | 198 | 0 | 4 |
| `spostamentoLimitato` | 202 | 0 | 0 |
| `wrapTunnel` | 0 | 202 | 0 |
| `allineamentoCorridoio` | 0 | 202 | 0 |
| `nessunDoppioConteggio` | 0 | 202 | 0 |

Senza fantasmi, con `p=1`, il gioco procede come con `p=0`: stessa sequenza di stati, 237 mosse su 237, punteggio 1780, e due
esecuzioni identiche. I tre test sui fantasmi danno `SKIP`.

### Costo

Tempo medio dentro `Game.move` nella sessione `gioco` con `p=1`, sotto CROCHET. Ogni riga viene da 2 sole esecuzioni, quindi i valori
sono indicativi.

| Configurazione | Tempo per mossa |
|---|---:|
| Senza suite (`p=0`), senza fantasmi | 0,74 ms |
| Senza fantasmi | 4,3–4,4 ms |
| Con fantasmi, Inky mai interrogato | 42–43 ms |
| Con fantasmi, limite su Inky a 8 (**attuale**) | 50–54 ms |
| Con fantasmi, limite su Inky a 12 | 22–107 ms |

Il costo maggiore viene da `nextMove()`. Nella sessione `fantasmi`, con limite a 12, il tempo è arrivato a 160–263 ms per mossa, perché la
mossa del giocatore aspetta il `moveLock` occupato dalle sessioni. Con il limite a 8 questa sessione non è stata misurata.

Le mosse del file partono ogni 100 ms, quindi con la suite a `p=1` il gioco reale rallenta in modo visibile. Con `p` bassa il costo
si riduce in proporzione alle sessioni attivate.

### Capacità di trovare difetti

Verificata senza agent, con difetti inseriti nello stato. Ogni test attivo ha dato `FAIL` quando atteso:

| Difetto inserito | Test che lo segnala |
|---|---|
| Giocatore su un muro | `nonSuMuro` |
| Giocatore fuori dalla griglia | `neiLimiti` |
| Giocatore non elencato tra gli occupanti | `neiLimiti` |
| Puntino nel tile del giocatore | `mangiaPuntino` |
| Punti senza puntino | `conservazione` |
| Puntino sparito | `conservazione` |
| Fantasma di prova diretto contro un muro | `muroDavanti` |
| Collegamento verso un tile lontano | `spostamentoLimitato` |
| Tunnel che non porta al lato opposto | `wrapTunnel` |

`wrapTunnel` ha anche dato `PASS` sul tunnel corretto. Non ho provato difetti nel codice di `Level.move` o di
`PlayerCollisions`: questa suite non li eseguirebbe direttamente.
