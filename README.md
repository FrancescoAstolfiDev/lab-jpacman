# lab-jpacman

Laboratorio per eseguire JPacman sotto gli agent di GROUCHO e osservare da terminale gli stati
catturati e le invocazioni della suite in-vivo (vedi `TEST-INVIVO.md`). Si possono usare due sessioni (`gioco` e
`fantasmi`), due modi di attivazione (LSH e probabilistico) e un elenco fisso di mosse per le
misurazioni.

## Avvio rapido

Prerequisiti, da eseguire una volta e ogni volta che cambia il codice:

```bash
cd ~/tesi/groucho
mvn install -pl groucho-core,lsh-invivo,groucho-lsh-rest,groucho-lab -DskipTests

cd ~/tesi/jpacman-framework
mvn clean install -DskipTests
```

Serve anche `groucho-crochet/target` già costruito, con la JRE strumentata `jre-inst`. Lo script
controlla i file necessari e indica quello mancante.

Con l'attivazione LSH il server deve essere attivo. Con `p=` non serve.

```bash
# Terminale 1: server LSH
~/tesi/groucho/groucho-lab/lsh-rest-server.sh

# Terminale 2: gioco
cd ~/tesi/lab-jpacman
./lab-jpacman.sh gioco
```

Nella finestra del gioco premi Start e muovi Pac-Man con le frecce. Gli stati e le suite compaiono
nel terminale.

## Parametri

```
./lab-jpacman.sh <gioco|fantasmi> [p=<0-1>] [seed=<intero>] [mosse[=<file>]] [senza-fantasmi] [reset-lsh] [tutto|debug]
```

| Parametro | Cosa fa | Vincoli |
|---|---|---|
| `gioco` | Cattura lo stato di Pac-Man a ogni mossa del giocatore | Obbligatorio, in alternativa a `fantasmi` |
| `fantasmi` | Cattura le posizioni di tutti i fantasmi a ogni loro tentativo di mossa | Obbligatorio, in alternativa a `gioco` |
| `p=0.2` | Attiva la suite con probabilità 0.2 invece di interrogare LSH | Tra 0 e 1 |
| `seed=42` | Rende ripetibili le estrazioni casuali | Richiede `p=` |
| `mosse` | Esegue `mosse/percorso-completo.txt`, poi chiude il gioco e stampa il riepilogo | |
| `mosse=<file>` | Esegue un altro elenco di mosse | Il file deve esistere |
| `senza-fantasmi` | Usa `board-senza-fantasmi.txt` | Richiede `mosse`, solo con `gioco` |
| `reset-lsh` | Azzera il server LSH prima di iniziare | Richiede `mosse` e il server attivo |
| `tutto` | Mostra tutto l'output degli agent | |
| `debug` | Attende un debugger su `localhost:5005` | |

L'output completo finisce in `lab-jpacman.log`, che viene sovrascritto a ogni esecuzione.

**Attenzione:** `reset-lsh` cancella gli stati del server sulla porta 8080, l'unico a cui il client
si collega.

## Sessioni

| | `gioco` | `fantasmi` |
|---|---|---|
| Metodo agganciato | `nl.tudelft.jpacman.game.Game.move` | `nl.tudelft.jpacman.level.Level.move` |
| JSON | `model.json` | `model-fantasmi.json` |
| Configurazione | `lab-jpacman.properties` | `lab-jpacman-fantasmi.properties` |
| Manager | `JPacmanStateGovernanceManager` | `GhostStateGovernanceManager` |
| Suite | `InVivoLiveGameSuite.runAll` | `InVivoLiveGameSuite.runAll` |
| Stato | `{direction-->X%tileX-->N%tileY-->M}` | `{Blinky-->(9,9)%Clyde-->(13,9)%Inky-->(11,7)%Pinky-->(11,9)}` |

Nella sessione `fantasmi` le mosse del giocatore non vengono valutate, quindi non generano stati né
suite, anche con `p=`. Il manager segnala inoltre tre situazioni:

- **`fermo`:** il fantasma ha fatto 3 tentativi di fila dalla stessa cella.
- **`ripartito`:** il fantasma ha cambiato cella dopo essere stato segnalato come fermo.
- **`senza tentativi`:** il fantasma non prova a muoversi da più di 2000 ms.

La suite e' in `jpacman-framework/src/test/java/nl/tudelft/jpacman/invivo/`: i suoi test sono descritti in
`TEST-INVIVO.md`.

## Attivazione

| | LSH (predefinita) | Probabilistica (`p=`) |
|---|---|---|
| Quando parte la suite | Se il server considera nuovo lo stato | A ogni chiamata valutata, con probabilità `p` |
| Server LSH | Necessario | Non contattato |
| Riga stampata | `stato: ... -> nuovo: true` | `stato: ... -> attivata: true (p=0.2)` |

In entrambi i modi non viene valutato nulla a gioco fermo.

## Mosse fisse per le misurazioni

```bash
cd ~/tesi/lab-jpacman

# Partita identica a ogni esecuzione
./lab-jpacman.sh gioco mosse senza-fantasmi reset-lsh        # con LSH
./lab-jpacman.sh gioco mosse senza-fantasmi p=0.2 seed=42    # probabilistica

# Con i fantasmi: stesse mosse, ma partite diverse
./lab-jpacman.sh gioco mosse p=0.2 seed=42
./lab-jpacman.sh fantasmi mosse p=0.2 seed=42
```

A fine esecuzione compare un riepilogo, per esempio:

```
[Replay] mosse=237/237 score=1780 vivo=true tempoInMoveMs=205.4 mediaPerMossaMs=0.87
[Riepilogo] stati=237 suite=36 errori=0
```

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

- **Sessione `fantasmi`:** il tempo misura solo le mosse del giocatore. Le sessioni girano sui thread
  dei fantasmi e si sentono solo come attesa del `moveLock`.
- **Mappa senza fantasmi:** non misura il comportamento dei fantasmi.
- **Thread delle mosse:** `ReplayMoves` le esegue sul thread principale, mentre con i tasti reali le
  esegue il thread della grafica.
- **Stampe:** rientrano nel tempo misurato, quindi nei confronti usa la stessa modalità di output.
- **Salvataggio:** il riepilogo non viene salvato. Il log viene sovrascritto alla corsa successiva.
- **Non provati:** `debug` e `tutto` insieme a `mosse`.

## Esperimenti su 50 file di mosse

`esperimenti.sh` esegue `lab-jpacman.sh` una volta per ogni file di mosse scelto da `mosse/set50` e aggiunge una riga per file al CSV di
quel comando, in `experiments/`. Accetta gli stessi parametri di `lab-jpacman.sh`, tranne `mosse`, `tutto` e `debug`, piu' questi due:

| Parametro | Cosa fa | Predefinito |
|---|---|---:|
| `file=<1-50>` | Quanti file usare, presi a intervalli regolari per coprire tutte le famiglie | 50 |
| `paralleli=<n>` | Quante partite far girare insieme | 1 |

```bash
./esperimenti.sh gioco senza-fantasmi reset-lsh
./esperimenti.sh file=10 paralleli=4 gioco senza-fantasmi p=0.2 seed=42
./esperimenti.sh file=20 paralleli=2 fantasmi p=1
```

Ogni comando ha un proprio file, con il nome ricavato dai parametri. L'ordine dei parametri non conta, e `file=` e `paralleli=` non fanno parte
del nome:

| Comando | File |
|---|---|
| `./esperimenti.sh gioco senza-fantasmi reset-lsh` | `experiments/gioco_reset-lsh_senza-fantasmi.csv` |
| `./esperimenti.sh paralleli=4 gioco senza-fantasmi p=0.2 seed=42` | `experiments/gioco_p=0.2_seed=42_senza-fantasmi.csv` |
| `./esperimenti.sh file=20 fantasmi p=1` | `experiments/fantasmi_p=1.csv` |

Ogni riga contiene:

- **Identificazione:** comando esatto, id e percorso del file di mosse, esito, data di inizio, durata e numero di partite in parallelo.
- **Misure del `[Replay]`:** mosse eseguite e totali, punteggio, `vivo`, `tempoInMoveMs`, `mediaPerMossaMs`.
- **Misure del `[Riepilogo]`:** stati, suite, test falliti, errori e, per ogni test, pass, skip e fail.

Rilanciando lo stesso comando si riparte dai file mancanti. Lo script si ferma subito se `lab-jpacman.sh` rifiuta i parametri o
il server LSH non risponde, e dopo 3 errori di fila. Se la suite cambia i suoi test, va aggiornato l'elenco `TESTS` nello script.

Con `reset-lsh` il server viene azzerato prima di **ogni** file, quindi i file sono confrontabili tra loro. Senza, il risultato di un
file dipende da quelli eseguiti prima.

### Partite in parallelo

Le partite in parallelo danno gli stessi stati, suite ed esiti delle partite in serie, ma **non gli stessi tempi**: si rallentano a vicenda. Su 8
file senza fantasmi, con `p=1`, sono passate da 5m23s a 1m51s in 4 alla volta, ma `mediaPerMossaMs` e' salita in media da 2,48 a 3,89 ms. Le
partite con LSH hanno rallentato di piu'. Per misurare i tempi usa `paralleli=1`, o confronta solo righe con lo stesso valore di `paralleli`.

Con LSH e `paralleli` maggiore di 1 serve `reset-lsh`: ogni partita usa un proprio server in una rete isolata, parte da zero e non tocca
il server sulla porta 8080. Ogni server occupa circa 500 MB di memoria.

### I file di mosse

`mosse/genera-set50.py` genera i file e `mosse/set50/indice.csv` li descrive. Rigenerandoli si ottengono sempre gli stessi. Un candidato
viene scartato se piu' del 60% delle sue coppie (tile, direzione) coincide con un file gia' accettato. Tra i 50 file la sovrapposizione e'
in media del 13%, al massimo del 57,5%.

| Famiglia | File | Mosse | Cosa fa |
|---|---:|---:|---|
| `copertura` | 6 | 363-471 | Mangia tutti i puntini, in ordini diversi |
| `regione` | 9 | 66-197 | Resta in una delle 9 zone della griglia |
| `casuale` | 10 | 76-288 | Passeggiata casuale |
| `tunnel` | 6 | 156-277 | Attraversa piu' volte il tunnel |
| `muri` | 6 | 128-230 | Va contro i muri e oscilla tra due tile |
| `fermo` | 5 | 78-158 | Raggiunge un tile e non si sposta piu' |
| `giro` | 8 | 84-113 | Visita i quattro angoli in ordini diversi |

### Limiti

- **Durata:** con `paralleli=1`, circa 35 minuti a comando senza fantasmi e 25 con i fantasmi, con le finestre del gioco che si aprono e si
  chiudono. Altri programmi attivi alterano i tempi.
- **Con i fantasmi:** Pac-Man muore presto, quindi conta solo l'inizio di ogni file e i file risultano meno diversi. Ogni file viene
  eseguito una sola volta, ma questi risultati cambiano a ogni esecuzione.

## Come funziona

Gli agent vanno caricati in quest'ordine:

1. **CROCHET:** gestisce checkpoint e rollback.
2. **groucho-lab:** legge il JSON e aggiunge `@TestableInVivo`.
3. **groucho-core:** vede l'annotazione e inietta la chiamata al test in-vivo.

Il gioco gira sulla JRE strumentata di CROCHET, in Java 8. Le classi di `src/` vengono ricompilate
dallo script quando un sorgente cambia, con il `javac` di Java 8 di sistema o quello di `JAVA8_HOME`,
perché il `javac` della JRE strumentata non funziona.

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
| `lab-jpacman.sh` | Unico script di avvio |
| `model.json`, `model-fantasmi.json` | Metodi da annotare e suite da invocare |
| `lab-jpacman.properties`, `lab-jpacman-fantasmi.properties` | Manager e pacchetti esclusi dagli agent |
| `src/labjpacman/AbstractJPacmanGovernanceManager.java` | Base comune dei manager |
| `src/labjpacman/JPacmanStateGovernanceManager.java` | Stato di Pac-Man |
| `src/labjpacman/GhostStateGovernanceManager.java` | Stato dei fantasmi |
| `src/labjpacman/ReplayMoves.java` | Esecuzione delle mosse fisse |
| `mosse/percorso-completo.txt` | Elenco di mosse predefinito |
| `board-senza-fantasmi.txt` | `board.txt` senza fantasmi |
| `classes/`, `lab-jpacman.log` | Generati dallo script |

In `jpacman-framework` ci sono due modifiche, non committate:

- `pom.xml`: dipendenza `groucho-core` con scope test.
- `src/test/java/nl/tudelft/jpacman/invivo/`: `InVivoLiveGameSuite`, usata dalla shell, e le classi precedenti `InvivoDummy` e `InvivoGhostsDummy`.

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
- Decidere se applicare `p` anche alle mosse del giocatore nella sessione `fantasmi`.
- Salvare ogni riepilogo in un CSV, per confrontare più comodamente le configurazioni.

## Problemi noti

- `mvn test` di JPacman fallisce con Java 17 per l'agent JaCoCo 0.8.1. Con Java 8 passano 45 test.
  Per il laboratorio basta `-DskipTests`.
- Il gioco si avvia solo con il `.sh`: lanciato normalmente da IntelliJ non ha gli agent, quindi non
  cattura stati e non invoca le suite.
