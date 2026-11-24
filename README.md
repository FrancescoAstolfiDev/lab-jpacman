# lab-jpacman

Laboratorio per eseguire JPacman sotto gli agent di GROUCHO e osservare da terminale gli stati
catturati e le invocazioni della suite in-vivo (vedi `TEST-INVIVO.md`). Comprende:

- **tre sessioni** (`gioco`, `fantasmi`, `fantasma`) e **due modi di attivazione** (LSH e probabilistico);
- una **coda delle sessioni** con `k` posti, con o senza attesa;
- **mosse fisse** per le misurazioni, anche con più partite nella stessa JVM;
- gli script per le campagne di misura: `esperimenti.sh`, `misure.sh` (con profiler) e `tabelle.sh`;
- il **modello analitico** a rete chiusa e la sua validazione (`modello-analitico/`).

## Struttura delle cartelle

Gli script cercano `groucho` e `jpacman-framework` **accanto** a `lab-jpacman`, nella stessa cartella
padre. Il nome della cartella padre non conta (qui è `~/tesi`):

```
<cartella>/
├── groucho/             https://github.com/FrancescoAstolfiDev/groucho           (branch feature/history-gm)
├── jpacman-framework/   https://github.com/FrancescoAstolfiDev/jpacman-framework (con la suite in-vivo)
└── lab-jpacman/         questo repository
```

Servono queste versioni dei due progetti: `GovernanceManagerQueuedByHistory`, da cui derivano i
manager, sta in groucho-lab del branch `feature/history-gm`, e la suite `InVivoLiveGameSuite` sta nei test
di jpacman-framework.

Altri requisiti:

- **Java 8**: per groucho e per compilare le classi di `src/`. Gli script usano
  `/usr/lib/jvm/java-8-openjdk-amd64`, oppure la cartella indicata in `JAVA8_HOME`.
- **JRE strumentata di CROCHET**: `groucho/groucho-crochet/target/jre-inst`, costruita a parte.
- **Server LSH**: solo per l'attivazione LSH, sulla porta 8080. Con più partite isolate
  (`esperimenti.sh ... reset-lsh` con `paralleli` > 1) ogni server gira in una rete separata creata
  con `unshare`.
- **Python 3** con `openpyxl` per `genera-tabelle.py`, e con `matplotlib` per il modello analitico.

## Avvio rapido

Build, da ripetere ogni volta che cambia il codice di groucho o di jpacman-framework (i percorsi sono
relativi a `lab-jpacman`):

```bash
cd ../groucho
JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64 mvn install -pl groucho-core,lsh-invivo,groucho-lsh-rest,groucho-lab -DskipTests

cd ../jpacman-framework
mvn clean install -DskipTests
```

groucho va costruito con Java 8. Con Java 17 la compilazione dei test di groucho-lab fallisce con
`module jdk.compiler does not "opens com.sun.tools.javac.processing"`, anche con `-DskipTests`, che
salta l'esecuzione dei test ma non la loro compilazione. jpacman-framework compila anche con Java 17.

`lab-jpacman.sh` controlla che ci siano tutti i file necessari e, se ne manca uno, lo indica.

### Build di jpacman-framework senza test

`-DskipTests` salta solo l'**esecuzione** dei test: le classi di test vengono comunque compilate. È
quello che serve, perché la suite in-vivo (`nl.tudelft.jpacman.invivo.InVivoLiveGameSuite`) sta nei
test e lo script la carica da `jpacman-framework/target/test-classes`. Non usare
`-Dmaven.test.skip=true`: salterebbe anche la compilazione dei test, e lo script si fermerebbe con
`File mancante: .../InVivoLiveGameSuite.class`.

Se hai modificato solo la suite, basta ricompilare i test, senza ricreare il jar:

```bash
cd ../jpacman-framework
mvn test-compile
```

### Primo avvio

Con l'attivazione LSH il server deve essere attivo. Con `p=` non serve.

```bash
# Terminale 1: server LSH
../groucho/groucho-lab/lsh-rest-server.sh

# Terminale 2: gioco
./lab-jpacman.sh gioco
```

Nella finestra del gioco premi Start e muovi Pac-Man con le frecce. Gli stati e le suite compaiono
nel terminale.

## Parametri di `lab-jpacman.sh`

```
./lab-jpacman.sh <gioco|fantasmi|fantasma> [p=<0-1>] [seed=<intero>] [k=<intero>] [attesa=si|no]
                 [mosse[=<file>[:<file>...]] [partite=<n>] [paralleli=<n>] [senza-fantasmi] [reset-lsh]]
                 [tutto|debug]
```

| Parametro | Cosa fa | Vincoli |
|---|---|---|
| `gioco` | Cattura lo stato di Pac-Man a ogni mossa del giocatore | Una sessione obbligatoria |
| `fantasmi` | Cattura le posizioni di tutti i fantasmi a ogni loro tentativo di mossa | Una sessione obbligatoria |
| `fantasma` | Cattura solo il fantasma che sta per muoversi (nome e cella); la suite controlla Pac-Man e quel fantasma | Una sessione obbligatoria |
| `p=0.2` | Attiva la suite con probabilità 0.2 invece di interrogare LSH | Tra 0 e 1 |
| `seed=42` | Rende ripetibili le estrazioni casuali | Richiede `p=` |
| `k=5` | Dimensione della coda delle sessioni (predefinita 10) | Intero >= 1 |
| `attesa=no` | Chi chiede una sessione accoda e prosegue, invece di attendere che sia servita | Predefinito `attesa=si` |
| `mosse` | Esegue `mosse/percorso-completo.txt`, poi chiude il gioco e stampa il riepilogo | |
| `mosse=<file>` | Esegue un altro elenco di mosse | Il file deve esistere |
| `mosse=<f1>:<f2>` | Una partita per file, tutte nella stessa JVM | I file devono esistere |
| `partite=3` | 3 partite per ogni file di mosse, nella stessa JVM e con le stesse mosse | Richiede `mosse` |
| `paralleli=4` | Con più partite, al massimo 4 in gioco insieme; le altre partono appena se ne libera il posto. Senza, partono tutte insieme | Richiede `mosse` |
| `senza-fantasmi` | Usa `board-senza-fantasmi.txt` | Richiede `mosse`, solo con `gioco` |
| `reset-lsh` | Azzera il server LSH prima di iniziare | Richiede `mosse` e il server attivo |
| `tutto` | Mostra tutto l'output degli agent | |
| `debug` | Attende un debugger su `localhost:5005` | |

L'output completo finisce in `lab-jpacman.log`, che viene sovrascritto a ogni esecuzione, oppure nel
file indicato da `LAB_JPACMAN_LOG`. `LAB_JPACMAN_JAVA_OPTS` aggiunge opzioni alla JVM dopo gli agent
di GROUCHO: lo usa `misure.sh` per caricare il profiler.

**Attenzione:** `reset-lsh` cancella gli stati del server sulla porta 8080, l'unico a cui il client
si collega.

## Sessioni

| | `gioco` | `fantasmi` | `fantasma` |
|---|---|---|---|
| Metodo agganciato | `nl.tudelft.jpacman.game.Game.move` | `nl.tudelft.jpacman.level.Level.move` | `nl.tudelft.jpacman.level.Level.move` |
| JSON | `model.json` | `model-fantasmi.json` | `model-fantasma.json` |
| Configurazione | `lab-jpacman.properties` | `lab-jpacman-fantasmi.properties` | `lab-jpacman-fantasma.properties` |
| Manager | `JPacmanStateGovernanceManager` | `GhostStateGovernanceManager` | `SingleGhostStateGovernanceManager` |
| Suite | `InVivoLiveGameSuite.runAll` | `InVivoLiveGameSuite.runAll` | `InVivoLiveGameSuite.runOnMover` |
| Stato | `{direction-->X%tileX-->N%tileY-->M}` | `{Blinky-->(9,9)%Clyde-->(13,9)%Inky-->(11,7)%Pinky-->(11,9)}` | `{ghost-->Pinky%tile-->(11,9)}` |

Nella sessione `fantasma` lo stato e il test riguardano lo stesso fantasma: `runOnMover` controlla
Pac-Man (muri, griglia, puntini, score) e la sola mossa successiva del fantasma che ha chiamato
`Level.move`. Gli stati possibili sono al più 4 × le celle percorribili, quindi si ripetono molto più
che in `fantasmi` (in una partita di prova, 104 stati distinti su 170 richieste). Il fantasma che
chiede la mossa è il primo riferimento del `Context`. Il controllo dei fantasmi fermi è lo stesso di
`fantasmi`.

Nelle sessioni `fantasmi` e `fantasma` le mosse del giocatore non vengono valutate, quindi non
generano stati né suite, anche con `p=`, e non entrano in coda. Il manager segnala inoltre tre
situazioni:

- **`fermo`:** il fantasma ha fatto 3 tentativi di fila dalla stessa cella.
- **`ripartito`:** il fantasma ha cambiato cella dopo essere stato segnalato come fermo.
- **`senza tentativi`:** il fantasma non prova a muoversi da più di 2000 ms.

La suite è in `jpacman-framework/src/test/java/nl/tudelft/jpacman/invivo/`: i suoi test sono descritti
in `TEST-INVIVO.md`.

## Attivazione

| | LSH (predefinita) | Probabilistica (`p=`) |
|---|---|---|
| Quando parte la suite | Se il server considera nuovo lo stato | A ogni chiamata valutata, con probabilità `p` |
| Server LSH | Necessario | Non contattato |
| Riga stampata | `stato: ... -> nuovo: true` | `stato: ... -> attivata: true (p=0.2)` |

In entrambi i modi non viene valutato nulla a gioco fermo.

I manager derivano da `GovernanceManagerQueuedByHistory` di groucho-lab. Lo script passa `p=`,
`seed=`, `k=` e `attesa=` come proprietà di sistema `groucho.lab.governance.activation.probability`,
`groucho.lab.governance.activation.seed`, `groucho.lab.governance.queue.size` e
`groucho.lab.governance.queue.wait`.

## Coda delle sessioni

Una richiesta che arriva mentre è in corso un'altra sessione viene messa in coda invece di essere
scartata. La coda ha `k` posti: oltre, la richiesta viene scartata e compare la riga
`coda piena (k=...), richiesta scartata`. Un solo thread alla volta serve la coda, in ordine di arrivo.

| | `attesa=si` (predefinito) | `attesa=no` |
|---|---|---|
| Chi accoda | Resta fermo finché la sua richiesta non è servita; se nessuno serve la coda, la serve lui | Prosegue subito; serve la coda solo se nessun altro lo sta facendo |
| Richieste in coda per thread | Al massimo una | Anche più d'una |
| Stato testato | Quello del momento della richiesta (il thread non va avanti; altri thread della stessa partita possono comunque muoversi) | Quello del momento in cui la richiesta viene servita |
| Costo | Ogni thread aspetta anche le sessioni accodate prima della sua | Minore per chi accoda |

La coda conta solo con più thread che chiedono sessioni: le sessioni `fantasmi` e `fantasma` (un
thread per fantasma) oppure più partite nella stessa JVM. Con una sola partita `gioco` le mosse
arrivano da un solo thread e la coda non si riempie mai.

Con `mosse`, a fine partita compare una riga con i contatori della coda:

```
[Coda] k=3 attesa=true accodate=188 scartate=16 eseguite=188 inAttesa=0
```

## Più partite nella stessa JVM

Con `mosse=<f1>:<f2>...` e/o `partite=N` le partite condividono il governance manager: una sola
sessione alla volta in tutta la JVM e una sola coda da `k` posti; con `p=` e `seed=` anche una sola
sequenza di estrazioni. Ogni partita esegue le mosse sul proprio thread. La sessione di una partita
blocca i fantasmi di quella partita (tramite il `moveLock` del suo livello), mentre le altre partite
si fermano solo quando chiedono a loro volta una sessione. `mediaPerMossaMs` di una partita comprende
il tempo passato ad attendere o a servire sessioni delle altre.

Con `paralleli=<n>` (lo usa `esperimenti.sh jvm=unica`) ne sono in gioco al massimo n: appena una
finisce parte la successiva, nell'ordine dei file. Ogni partita viene creata quando parte; alla fine i
suoi fantasmi e il suo ridisegno vengono fermati e la finestra chiusa, quindi una partita finita non
chiede più sessioni e non invoca più metodi del gioco.

Come si distinguono le partite nell'output (`Partite.java`):

- ogni riga stampata da un thread di una partita, o da chi sta servendo una sua sessione, comincia
  con `@p<n> ` (n da 1, nell'ordine dei file); le righe dei thread condivisi (main, AWT, agent)
  restano senza prefisso;
- a fine esecuzione il log viene diviso anche in `lab-jpacman.<n>.log`, uno per partita, con le righe
  della partita senza prefisso più quelle condivise;
- compaiono una riga `[ReplayPartita] partita=<n> ...` e una `[Riepilogo] partita=<n> ...` per
  partita, oltre a `[Replay]` e `[Riepilogo]` con i totali (mosse, score e tempo sommati, `vivo=true`
  solo se tutte le partite finiscono vive);
- una riga `[ReplayThread] partita=<n> thread=<nome>` per ogni thread di una partita, usata da
  `esperimenti.sh` per dividere i dati del profiler.

## Mosse fisse per le misurazioni

```bash
# Partita identica a ogni esecuzione
./lab-jpacman.sh gioco mosse senza-fantasmi reset-lsh        # con LSH
./lab-jpacman.sh gioco mosse senza-fantasmi p=0.2 seed=42    # probabilistica

# Con i fantasmi: stesse mosse, ma partite diverse
./lab-jpacman.sh gioco mosse p=0.2 seed=42
./lab-jpacman.sh fantasmi mosse p=0.2 seed=42

# Più partite nella stessa JVM, al massimo 2 insieme
./lab-jpacman.sh fantasmi mosse=mosse/set50/m01-copertura.txt:mosse/set50/m07-regione.txt partite=2 paralleli=2 p=0.2 seed=42
```

A fine esecuzione compare un riepilogo, per esempio:

```
[Replay] mosse=237/237 score=1780 vivo=true tempoInMoveMs=205.4 mediaPerMossaMs=0.87
[Riepilogo] stati=237 suite=36 test-falliti=0 errori=0
```

seguito da una riga `[Riepilogo] <test> pass=... skip=... fail=...` per ogni test della suite.

`percorso-completo.txt` contiene 237 mosse che mangiano tutti i pellet di `board.txt`. Un elenco di
mosse ha questo formato:

```
# I commenti e le righe vuote vengono ignorati
WEST 1
NORTH 2
WEST 5
```

### Cosa è ripetibile

| Configurazione | Due esecuzioni uguali? | Risultato |
|---|---|---|
| `gioco`, senza fantasmi, `p=0.2 seed=42` | **Identiche** | 237 mosse, 36 suite |
| `gioco`, senza fantasmi, LSH con `reset-lsh` | **Identiche** | 237 mosse, 19 suite |
| `gioco`, con fantasmi, `p=0.2 seed=42` | Diverse | Morte a 44 e 42 mosse, 4 e 3 suite |
| `fantasmi`, `p=0.2 seed=42` | Diverse | Morte a 47 e 44 mosse, 6 e 6 suite |

Il confronto riguarda le righe di stato e di suite, non i tempi, che variano anche tra esecuzioni
identiche.

- **Con i fantasmi:** sono casuali e hanno thread propri, quindi `seed=` non basta. Pac-Man segue il
  percorso senza evitarli e muore presto. Conviene ripetere più volte e confrontare le medie.
- **Con LSH:** senza `reset-lsh` il risultato dipende dalle esecuzioni precedenti. Una terza
  esecuzione senza reset ha dato 0 suite, contro le 19 ottenute dopo il reset.
- **Con più partite nella stessa JVM:** la sequenza di `seed=` è condivisa, quindi le estrazioni di
  una partita dipendono da quando le altre chiedono una sessione.

### Quale tempo confrontare

Le mosse sono a intervallo fisso di 100 ms, quindi la durata totale non mostra il costo delle
sessioni. Usa `mediaPerMossaMs`, che misura il tempo dentro `Game.move`, sessioni comprese.

| Sessione `gioco`, senza fantasmi | Media per mossa | Suite |
|---|---|---|
| `p=0` | 0.49 ms | 0 |
| `p=0.2 seed=42` | 0.87 e 0.77 ms | 36 |
| `p=0.2 seed=7` | 0.76 ms | 39 |
| `p=1` | 1.43 ms | 237 |
| LSH con `reset-lsh` | 11.41 e 10.13 ms | 19 |
| LSH senza reset, stati già noti | 9.05 ms | 0 |

Sono poche esecuzioni, quindi solo indicative. Per i confronti servono più ripetizioni. LSH costa
molto di più perché a ogni mossa interroga il server, anche quando non parte nessuna suite.

### Limiti delle misure

- **Sessioni `fantasmi` e `fantasma`:** `mediaPerMossaMs` misura solo le mosse del giocatore. Le
  sessioni girano sui thread dei fantasmi e si sentono solo come attesa del `moveLock`. Per i tempi
  delle sessioni usa `misure.sh`.
- **Mappa senza fantasmi:** non misura il comportamento dei fantasmi.
- **Thread delle mosse:** `ReplayMoves` le esegue su un thread proprio per ogni partita, mentre con i
  tasti reali le esegue il thread della grafica.
- **Stampe:** rientrano nel tempo misurato, quindi nei confronti usa la stessa modalità di output.
- **Salvataggio:** `lab-jpacman.sh` non salva il riepilogo e sovrascrive il log a ogni esecuzione.
  Per conservare i risultati usa `esperimenti.sh` o `misure.sh`.
- **Non provati:** `debug` e `tutto` insieme a `mosse`.

## Esperimenti su 50 file di mosse

`esperimenti.sh` gioca una partita per ogni file di mosse scelto da `mosse/set50` e aggiunge una riga
per file al CSV di quel comando, in `experiments/`. Accetta gli stessi parametri di `lab-jpacman.sh`,
tranne `mosse`, `tutto` e `debug`, più questi:

| Parametro | Cosa fa | Predefinito |
|---|---|---:|
| `file=<1-50>` | Quanti file usare, presi a intervalli regolari per coprire tutte le famiglie | 50 |
| `paralleli=<n>` | Quante partite far girare insieme; `paralleli=1` gioca una partita alla volta | 4 |
| `jvm=distinte` | Ogni partita in una propria JVM, fino a `paralleli` JVM insieme, ognuna con il proprio governance manager | Sì |
| `jvm=unica` | Tutte le partite in **una sola JVM**, al massimo `paralleli` in gioco insieme: appena una finisce parte la successiva. Condividono il governance manager (una sessione alla volta, una sola coda) per tutta l'esecuzione. Non si usa con `partite=` | No |
| `ordine=numero` | I file in ordine di numero: copertura, regione, casuale, tunnel, muri, fermo, giro | Sì |
| `ordine=inverso` | Dal numero più alto: giro, fermo, muri, tunnel, casuale, regione, copertura. Prima i casi che esplorano pochi stati | No |
| `ordine=casuale[:<seme>]` | Mescolati con il seme indicato (stesso seme, stesso ordine); senza seme ne viene scelto e stampato uno, che finisce nel nome del CSV | No |
| `reset-lsh-unico` | Azzera il server LSH sulla porta 8080 una sola volta, prima del primo file: i file condividono lo stato | No |

```bash
./esperimenti.sh gioco senza-fantasmi reset-lsh
./esperimenti.sh file=10 gioco senza-fantasmi p=0.2 seed=42
./esperimenti.sh file=20 paralleli=2 fantasmi p=1
./esperimenti.sh file=50 jvm=unica fantasmi p=0.2 seed=32 k=100
./esperimenti.sh file=50 jvm=unica fantasmi reset-lsh ordine=casuale:7
```

Ogni comando ha un proprio file, con il nome ricavato dai parametri in ordine alfabetico. `file=` non
fa parte del nome; `paralleli=` solo se diverso da 4; `jvm=` solo se `unica`; `ordine=` solo se
diverso da `numero`:

| Comando | File |
|---|---|
| `./esperimenti.sh gioco senza-fantasmi reset-lsh` | `experiments/gioco_reset-lsh_senza-fantasmi.csv` |
| `./esperimenti.sh file=10 gioco senza-fantasmi p=0.2 seed=42` | `experiments/gioco_p=0.2_seed=42_senza-fantasmi.csv` |
| `./esperimenti.sh file=20 paralleli=2 fantasmi p=1` | `experiments/fantasmi_p=1_paralleli=2.csv` |
| `./esperimenti.sh file=50 jvm=unica fantasmi p=0.2 k=100` | `experiments/fantasmi_jvm=unica_k=100_p=0.2.csv` |

Ogni riga contiene:

- **Identificazione:** comando esatto, id e percorso del file di mosse, esito, data di inizio, durata e
  numero di partite in parallelo. Con `jvm=unica` la durata è quella dell'intera JVM.
- **Misure del `[Replay]`:** mosse eseguite e totali, punteggio, `vivo`, `tempoInMoveMs`, `mediaPerMossaMs`.
- **Misure del `[Riepilogo]`:** stati, suite, test falliti, errori e, per ogni test, pass, skip e fail.
  Con `jvm=unica` sono quelle della singola partita.

Rilanciando lo stesso comando si riparte dai file mancanti. Lo script si ferma subito se
`lab-jpacman.sh` rifiuta i parametri o il server LSH non risponde, e dopo 3 errori di fila. Il limite
di tempo è di 600 s per partita (con `jvm=unica`, per ogni turno di `paralleli` partite). Se la suite
cambia i suoi test, va aggiornato l'elenco `TESTS` nello script.

Con LSH si sceglie come azzerare il server:

| Parametro | Quando viene azzerato | Stato tra un file e l'altro |
|---|---|---|
| `reset-lsh` | Prima di **ogni** file (con `paralleli` > 1 e `jvm=distinte`, un server isolato per partita); con `jvm=unica` una volta, prima della JVM | Indipendente con `jvm=distinte`; condiviso con `jvm=unica` |
| `reset-lsh-unico` | **Una sola volta**, prima del primo file, sul server della porta 8080 | Condiviso: ogni file vede gli stati salvati dai precedenti |
| nessuno | Mai | Dipende da tutto ciò che è stato eseguito prima |

`reset-lsh-unico` è alternativo a `reset-lsh` e vale solo con LSH. Con `paralleli` maggiore di 1 tutte
le partite usano lo stesso server sulla porta 8080: gli stati condivisi dipendono dall'ordine in cui le
partite lo interrogano, che cambia a ogni esecuzione, quindi due corse uguali possono dare suite
diverse. Lo script lo segnala con un avviso. Per risultati ripetibili usa `paralleli=1`. Non si può
riprendere una corsa interrotta, perché lo stato del server non sarebbe più lo stesso: il CSV deve
essere vuoto, altrimenti va spostato o rinominato. Il parametro fa parte del nome del CSV, ma non
compare nella colonna `comando`, perché non viene passato a `lab-jpacman.sh`.

Variabili d'ambiente, usate da `misure.sh` e descritte nell'intestazione dello script:
`ESPERIMENTI_DIR` (directory del CSV), `ESPERIMENTI_DATI_DIR` (conserva log e dati di ogni partita) e
`ESPERIMENTI_JAVA_OPTS` (opzioni della JVM di ogni partita).

### Partite in parallelo

Le partite in parallelo danno gli stessi stati, suite ed esiti delle partite in serie, ma **non gli
stessi tempi**: si rallentano a vicenda. Su 8 file senza fantasmi, con `p=1`, sono passate da 5m23s a
1m51s in 4 alla volta, ma `mediaPerMossaMs` è salita in media da 2,48 a 3,89 ms. Le partite con LSH
hanno rallentato di più. Per misurare i tempi usa `paralleli=1`, o confronta solo righe con lo stesso
valore di `paralleli`.

Con LSH, `jvm=distinte` e `paralleli` maggiore di 1 serve `reset-lsh` o `reset-lsh-unico`. Con
`reset-lsh` ogni partita usa un proprio server in una rete isolata, parte da zero e non tocca il server
sulla porta 8080. Ogni server occupa circa 500 MB di memoria. Con `reset-lsh-unico`, o con
`jvm=unica`, tutte le partite condividono il server sulla porta 8080, quindi stati e suite non sono più
quelli delle partite in serie.

### I file di mosse

`mosse/genera-set50.py` genera i file e `mosse/set50/indice.csv` li descrive. Rigenerandoli si
ottengono sempre gli stessi. Un candidato viene scartato se più del 60% delle sue coppie (tile,
direzione) coincide con un file già accettato. Tra i 50 file la sovrapposizione è in media del 13%, al
massimo del 57,5%.

| Famiglia | File | Mosse | Cosa fa |
|---|---:|---:|---|
| `copertura` | 6 | 363-471 | Mangia tutti i puntini, in ordini diversi |
| `regione` | 9 | 66-197 | Resta in una delle 9 zone della griglia |
| `casuale` | 10 | 76-288 | Passeggiata casuale |
| `tunnel` | 6 | 156-277 | Attraversa più volte il tunnel |
| `muri` | 6 | 128-230 | Va contro i muri e oscilla tra due tile |
| `fermo` | 5 | 78-158 | Raggiunge un tile e non si sposta più |
| `giro` | 8 | 84-113 | Visita i quattro angoli in ordini diversi |

### Limiti

- **Durata:** con `paralleli=1`, circa 35 minuti a comando senza fantasmi e 25 con i fantasmi, con le
  finestre del gioco che si aprono e si chiudono. Altri programmi attivi alterano i tempi.
- **Con i fantasmi:** Pac-Man muore presto, quindi conta solo l'inizio di ogni file e i file risultano
  meno diversi. Ogni file viene eseguito una sola volta, ma questi risultati cambiano a ogni esecuzione.

## Misure con `misure.sh`

`misure.sh` gioca le partite di `esperimenti.sh` sotto un profiler (`src/profiler`, un agent caricato
dopo quelli di GROUCHO e compilato in `classes-profiler/`) e calcola, su tutte le partite riuscite:

1. **Flusso di invocazione per thread:** per ogni thread, metodi di JPacman invocati, finestra di
   attività, chiamate al secondo e metodo più chiamato; quanti thread invocano metodi in parallelo,
   secondo per secondo.
2. **Durata media di una sessione in-vivo:** dalla decisione di attivare alla fine del rollback
   (righe `sessione in-vivo: durataMs=...` del governance manager).
3. **Tempo medio di esecuzione di un metodo di JPacman:** su tutte le invocazioni, senza il metodo
   annotato (che comprende le sessioni) e come mediana dei tempi medi dei metodi.
4. **Probabilità che un metodo sia annotato:** metodi annotati / metodi totali × 100.
5. **fractested pesato:** frazione delle richieste di sessione in-vivo che cadono su uno stato già
   testato; 1 − fractested è la probabilità che la prossima richiesta cada su uno stato mai testato.
   Con `p=` uno stato è già testato se lo stesso stato catturato ha già avuto una sessione nella
   stessa partita; con LSH se il server lo considera simile a uno già testato (`nuovo: false`). Il
   valore cresce durante la partita, quindi è dato anche sull'ultimo quarto delle richieste di ogni
   partita. Sono riportati anche il fractested uniforme (stati coperti / stati distinti) e la stima di
   Good-Turing della probabilità che la prossima richiesta sia su uno stato mai visto (stati visti una
   sola volta / richieste). Le richieste scartate dalla coda non entrano nel conto.

```bash
./misure.sh file=1 gioco p=0.2 seed=42 senza-fantasmi
./misure.sh file=10 paralleli=4 gioco p=0.2 seed=42
./misure.sh file=5 fantasmi p=1 partite=2 k=10
./misure.sh file=8 paralleli=4 jvm=unica fantasmi p=0.2 seed=42 k=10
./misure.sh file=10 gioco senza-fantasmi reset-lsh
./misure.sh file=50 paralleli=4 jvm=unica fantasmi reset-lsh ordine=inverso
```

Accetta gli stessi parametri di `esperimenti.sh` (`file=`, `paralleli=`, `jvm=`, `ordine=`,
`reset-lsh`, `reset-lsh-unico` e quelli di `lab-jpacman.sh` tranne `mosse`, `tutto` e `debug`), con lo
stesso significato. Senza `file=` gioca tutti i 50 file di `mosse/set50`. Con `paralleli=` maggiore di
1 le partite si contendono i core, quindi tempi e durate crescono. Con `jvm=unica` le misure restano
per partita: log e thread di ogni partita vengono separati, e i thread condivisi della JVM (main, AWT)
contano per 1/(numero di partite) in ogni partita.

I risultati vanno in `misure/<data>_<parametri>/` (la cartella `misure/` non è nel repository: può
arrivare a decine di GB):

| File | Contenuto |
|---|---|
| `report.txt` | Il riepilogo delle cinque misure |
| `<comando>.csv` | Il CSV di `esperimenti.sh`, una riga per file di mosse |
| `partite.csv` | Per ogni partita: thread, chiamate, sessioni, durata media delle sessioni, tempo medio dei metodi e fractested |
| `tutti-fractested.csv` | Le richieste di sessione una per una: stato, se è stata testata, se lo stato era già testato, fractested cumulato e sulle ultime 20 richieste |
| `partite/<id>/` | CSV del profiler, log e output di ogni partita (con `jvm=unica` anche `partite/jvm-<id>/` con il log completo della JVM) |
| `tutti-*.csv`, `metodi-riepilogo.csv` | I dati del profiler di tutte le partite riuscite |

Entrano nelle misure solo le partite con esito `ok`.

Cosa conta come metodo: i metodi delle classi `nl.tudelft.jpacman`, esclusi costruttori,
inizializzatori statici, metodi astratti e sintetici (lambda) e quelli aggiunti da CROCHET
(`$$crijAccess`, `crijGET$$...`, `$$CRIJpropagateRollback`). Le chiamate fatte dalla suite durante una
sessione non sono chiamate del gioco: compaiono solo nella colonna `inSessione`. Il tempo di un metodo
è inclusivo, e il profiler aggiunge qualche decina di nanosecondi a ogni chiamata.

## Tabelle con `tabelle.sh`

`tabelle.sh` lancia con `misure.sh` tutte le corse necessarie e compila tre tabelle:

| Tabella | Colonne | Righe |
|---|---|---|
| `costanti` | — (aggregata sulle corse della tabella probabilità) | metodi annotati, metodi invocati, probabilità di invocazione di un metodo annotato, λ (metodi/s), metodi annotati/s, E(T<sub>esecuzione</sub>) |
| `probabilita` | una per ogni valore di `p=`, con `thread=` partite in parallelo | tempo di sessione in-vivo, sessioni lanciate, porzione di stati nuovi esplorati |
| `thread` | una per ogni valore di `n=`, tutte con `p=<pt>` | metodi/s, metodi annotati/s, tempo di sessione in-vivo |

```bash
./tabelle.sh partite=50 thread=4 p="1e-4 1e-3 1e-2 0.1 0.2 0.5 0.6 0.7 0.8 0.9 1" n="1 2 3 4" pt=0.2 fantasmi
./tabelle.sh partite=50 thread=4 p="0.2" n="4" pt=0.2 fantasmi jvm=unica k=100 seed=32
./tabelle.sh rifai=tabelle/<data>        # ricompila le tabelle da corse già fatte
```

`partite=` è il numero di file di mosse per corsa (il `file=` di `misure.sh`); gli altri parametri
(sessione, `seed=`, `k=`, `attesa=`, `jvm=`, ...) valgono per tutte le corse. Le tabelle sono solo con
`p=`: `reset-lsh` e `reset-lsh-unico` non si usano. Una corsa già fatta nella stessa invocazione non
viene ripetuta; una corsa fallita lascia vuote le sue celle.

I risultati vanno in `tabelle/<data>/`: `costanti.csv`, `probabilita.csv`, `thread.csv`, le stesse
tabelle allineate in `tabelle.txt`, i parametri in `parametri.txt`, le corse in `corse.txt` (chiave,
directory di `misure/` e comando) e i report di ogni corsa in `misure/`. `rifai=` rilegge le directory
di `misure/` indicate in `corse.txt`, quindi funziona solo sulla macchina che le ha prodotte.

### `genera-tabelle.py`

Produce `TABELLE.md` e `TABELLE.xlsx` (richiede `openpyxl`) dalle campagne in `tabelle/`:

- dati principali, JVM distinte: `tabelle/20261115-203116/`;
- confronto con la JVM unica: l'ultima campagna completa con `jvm=unica`, oppure quella passata come
  argomento;
- JVM unica precedente: `tabelle/20261113-135205/`, in un foglio a parte.

```bash
python3 genera-tabelle.py [tabelle/<data>]
```

`TABELLE-20261117.md` e `TABELLE-20261117.xlsx` sono una versione precedente, conservata per confronto.

## Modello analitico

`modello-analitico/` contiene un modello a rete chiusa della sessione `fantasmi` (i fantasmi come
clienti della coda delle sessioni in-vivo, Pac-Man fuori dalla coda) e la sua validazione sulle misure:

| File | Contenuto |
|---|---|
| `load.py` | Legge le misure della campagna `tabelle/20261115-203116` e scrive `data.pkl` |
| `analisi.py` | Modello con JVM distinte e validazione; scrive `risultati.json` e `fig/f*.png` |
| `analisi_jvm_unica.py` | Valori del modello per la campagna con JVM unica (`tabelle/20261117-161152`); scrive `risultati_jvm_unica.json` |
| `mva_n.py` | MVA della JVM unica per N = 1..4 partite in parallelo; scrive `risultati_mva_n.json` |
| `schema_rete_chiusa*.py` | Schemi della rete in `fig/` |
| `jrand.py` | `java.util.Random` in Python, per riprodurre le estrazioni di `seed=` |
| `DATI_E_FORMULE*.md` | Da dove viene ogni grandezza, come si calcola e quanto vale |
| `genera-docx.js` | Genera il documento Word del modello (il `.docx` non è nel repository) |

```bash
cd modello-analitico
python3 analisi.py              # usa data.pkl, già presente
python3 analisi_jvm_unica.py
python3 mva_n.py
```

`data.pkl` è già nel repository, quindi `analisi.py` funziona senza le misure grezze. `load.py` invece
legge i file di `misure/`, che non sono nel repository, e ha il percorso di `lab-jpacman` scritto nella
variabile `BASE`: per rigenerare `data.pkl` vanno rifatte le misure e aggiornato `BASE`.

## Come funziona

Gli agent vanno caricati in quest'ordine:

1. **CROCHET:** gestisce checkpoint e rollback.
2. **groucho-lab:** legge il JSON e aggiunge `@TestableInVivo`.
3. **groucho-core:** vede l'annotazione e inietta la chiamata al test in-vivo.

Il gioco gira sulla JRE strumentata di CROCHET, in Java 8. Le classi di `src/labjpacman` vengono
ricompilate in `classes/` quando un sorgente cambia o quando cambia il jar di groucho-lab, con il
`javac` di Java 8 di sistema o quello di `JAVA8_HOME`, perché il `javac` della JRE strumentata non
funziona. Un lock evita che più partite avviate insieme le compilino nello stesso momento.

### Scelte nei manager

`AbstractJPacmanGovernanceManager` contiene la parte comune e fa due cose che GROUCHO non prevede:

- **Niente pausa degli altri thread:** GROUCHO ignora `pauseOtherThreads` e `carvingDepth` del JSON e
  crea il `Context` sempre con pausa attiva. In JPacman la sessione restava in attesa dei fantasmi,
  fermi sul `moveLock`, e il gioco si bloccava al primo pellet. L'override di
  `runInvivoTestingSession` crea un `Context` senza pausa, senza modificare GROUCHO.
- **Sessione dentro il `moveLock`:** impedisce che il rollback annulli le mosse fatte da altri thread
  durante la sessione. Il campo è privato in `Level`, quindi viene letto via reflection.

Lo stato è costruito nel manager e non dallo `StateCarver`, perché le coordinate non sono un campo:
`Square` non conosce la propria posizione, quindi il manager la cerca sulla board.

## File

| Percorso | Contenuto |
|---|---|
| `lab-jpacman.sh` | Avvio di una o più partite sotto GROUCHO |
| `esperimenti.sh` | Partite sui file di `mosse/set50`, una riga di CSV per file |
| `misure.sh` | `esperimenti.sh` sotto il profiler, con il calcolo delle misure |
| `tabelle.sh` | Campagne di `misure.sh` e tabelle riassuntive |
| `genera-tabelle.py` | `TABELLE.md` e `TABELLE.xlsx` dalle campagne in `tabelle/` |
| `model.json`, `model-fantasmi.json`, `model-fantasma.json` | Metodi da annotare e suite da invocare |
| `lab-jpacman.properties`, `lab-jpacman-fantasmi.properties`, `lab-jpacman-fantasma.properties` | Manager e pacchetti esclusi dagli agent |
| `src/labjpacman/AbstractJPacmanGovernanceManager.java` | Base comune dei manager |
| `src/labjpacman/JPacmanStateGovernanceManager.java` | Stato di Pac-Man |
| `src/labjpacman/GhostStateGovernanceManager.java` | Stato dei fantasmi |
| `src/labjpacman/SingleGhostStateGovernanceManager.java` | Stato del solo fantasma che si muove |
| `src/labjpacman/Partite.java` | Prefisso `@p<n>` delle righe con più partite nella stessa JVM |
| `src/labjpacman/ReplayMoves.java` | Esecuzione delle mosse fisse, anche per più partite |
| `src/profiler/` | Agent del profiler usato da `misure.sh` |
| `mosse/percorso-completo.txt` | Elenco di mosse predefinito |
| `mosse/set50/`, `mosse/genera-set50.py` | I 50 file di mosse degli esperimenti e il loro generatore |
| `board-senza-fantasmi.txt` | `board.txt` senza fantasmi |
| `experiments/` | CSV di `esperimenti.sh` |
| `tabelle/` | Campagne di `tabelle.sh` |
| `TABELLE.md`, `TABELLE.xlsx` | Tabelle riassuntive delle misure |
| `modello-analitico/` | Modello analitico e validazione |
| `TEST-INVIVO.md` | I test della suite in-vivo |

Generati e **non** nel repository (vedi `.gitignore`): `classes/`, `classes-profiler/`, `misure/`,
`lab-jpacman.log` e `lab-jpacman.<n>.log`, `__pycache__/`, i documenti `.docx`.

In `jpacman-framework` (commit "Integrazione con GROUCHO: suite in-vivo e CI") ci sono:

- `pom.xml`: dipendenza `groucho-core` con scope test.
- `src/test/java/nl/tudelft/jpacman/invivo/`: `InVivoLiveGameSuite`, usata dagli script, e le classi
  precedenti `InvivoDummy` e `InvivoGhostsDummy`.

## Osservazioni emerse

### Fantasmi fermi

Su JVM senza agent, in 8 partite, il tempo massimo senza movimento è stato:

| Fantasma | Fermo fino a | Partite con fermi lunghi |
|---|---|---|
| Blinky | 280 ms | |
| Pinky | 229 ms | |
| Clyde | 1033 ms | 2 su 8 |
| Inky | 3838 ms | 6 su 8 |

Le pause quindi non dipendono dagli agent.

- **Inky (misurato):** `Navigation.shortestPath` con `traveller=null` ha un costo che cresce molto
  con la distanza, per i duplicati in coda: 468 ms a distanza 14, 6289 ms a distanza 16, oltre 15 s
  a distanza 18.
- **Clyde (ipotesi dal codice, non misurata):** va nella direzione opposta senza controllare se c'è
  un muro.

Questi difetti di JPacman non sono stati corretti.

### LSH confonde molti stati

Gli stati sono stringhe corte, e il server ne considera già noti molti che non lo sono. Per questo in
LSH le suite sono poche: 19 su 237 stati catturati, anche se parte di quegli stati si ripete nel
percorso.

## Punti aperti

- Scrivere un test per i difetti di Inky e Clyde, o correggerli.
- Migliorare la sensibilità di LSH, agendo sulla codifica dello stato o sui parametri.
- Decidere se applicare `p` anche alle mosse del giocatore nelle sessioni `fantasmi` e `fantasma`.
- Rendere configurabili i percorsi di `groucho` e `jpacman-framework` (oggi devono stare accanto a
  `lab-jpacman`) e il `BASE` di `modello-analitico/load.py`.

## Problemi noti

- `mvn test` di JPacman fallisce con Java 17 per l'agent JaCoCo 0.8.1. Con Java 8 passano 45 test.
  Per il laboratorio basta `-DskipTests`.
- Il gioco si avvia solo con il `.sh`: lanciato normalmente da IntelliJ non ha gli agent, quindi non
  cattura stati e non invoca le suite.
