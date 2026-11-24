# Tabelle delle misure in-vivo

Dati: `tabelle/20261115-203116/`, prodotti da

```bash
./tabelle.sh partite=50 thread=4 p="0.0001 0.001 0.01 0.1 0.2 0.5 0.6 0.7 0.8 0.9 1" n="1 2 3 4" pt=0.2 fantasmi
```

- Sessione `fantasmi`, metodo annotato `nl.tudelft.jpacman.level.Level.move`, coda k=10 con attesa (valori predefiniti).
- **JVM distinte**: ogni partita gira in una propria JVM, al massimo N insieme. Ogni JVM ha il proprio governance manager (una propria coda e una sessione alla volta) e il proprio generatore casuale con seme casuale: le estrazioni delle partite sono indipendenti.
- 50 partite (file di mosse) per corsa, 14 corse, tutte le 700 partite riuscite.
- Nessuna richiesta scartata in nessuna corsa (0 in totale): ogni coda serve solo i 4 fantasmi della propria partita (Pac-Man non entra in coda).

Le tabelle sono generate da `genera-tabelle.py` (che scrive anche `TABELLE.xlsx`). La campagna precedente con JVM unica (`tabelle/20261113-135205/`) è nel foglio "JVM unica" di `TABELLE.xlsx` e nel confronto in fondo.

## Costanti

Valori aggregati sulle 11 corse della tabella 1 (N=4, 550 partite).

| Grandezza | Valore |
|---|---:|
| Partite in parallelo (JVM) | 4 |
| Numero partite per corsa | 50 |
| Numero metodi annotati | 1 |
| Numero totale di metodi invocati | 140 |
| Probabilità di invocazione di un metodo annotato | 0.714 % |
| λ: frequenza metodi/s | 308 437 |
| Frequenza metodi annotati/s | 21.19 |
| E(T<sub>esecuzione</sub>): tempo medio di esecuzione di un metodo | 17.901 µs |
| P<sub>t</sub> (tabella 2) | 0.2 |

## Tabella 1: al variare della probabilità di attivazione p

JVM distinte, N=4 partite in parallelo, 50 partite per colonna.

| | p=10⁻⁴ | p=10⁻³ | p=10⁻² | p=0.1 | p=0.2 | p=0.5 | p=0.6 | p=0.7 | p=0.8 | p=0.9 | p=1 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **λ: tasso di invocazione metodi (1/s)** | 374 018 | 370 166 | 347 448 | 314 154 | 297 877 | 283 208 | 291 882 | 284 280 | 273 248 | 286 385 | 270 141 |
| **λ<sub>invivo</sub>: tasso di invocazione metodi in-vivo (1/s)** | 0.00 | – | 0.14 | 1.26 | 2.55 | 5.77 | 6.72 | 8.00 | 8.87 | 9.92 | 10.65 |
| **E(T<sub>esecuzione</sub>): tempo di esecuzione di un metodo (µs)** | 11.46 | 11.82 | 14.69 | 16.21 | 17.94 | 20.03 | 18.44 | 20.26 | 21.59 | 20.16 | 25.68 |
| Frequenza metodi annotati/s | 23.90 | 23.73 | 22.82 | 21.83 | 21.32 | 20.49 | 20.49 | 20.08 | 19.77 | 19.73 | 18.91 |
| **Tempo sessione in-vivo, media (ms)** | 158.1 | – | 208.9 | 58.4 | 44.3 | 32.6 | 29.4 | 29.6 | 29.1 | 27.6 | 28.5 |
| Tempo sessione in-vivo, mediana (ms) | 158.1 | – | 185.3 | 25.0 | 20.7 | 18.6 | 16.9 | 17.2 | 17.3 | 16.7 | 15.6 |
| Prima sessione di ogni JVM, media (ms) | 158.1 | – | 267.3 | 241.1 | 271.9 | 273.6 | 272.1 | 304.7 | 297.1 | 276.6 | 311.7 |
| Sessioni successive, media (ms) | – | – | 55.0 | 29.9 | 28.3 | 25.7 | 23.8 | 24.5 | 24.6 | 23.8 | 24.7 |
| **Numero di sessioni in-vivo lanciate** | 1 | 0 | 40 | 370 | 762 | 1 797 | 2 234 | 2 771 | 3 013 | 3 355 | 3 750 |
| Sessioni per partita | 0.02 | 0.00 | 0.80 | 7.40 | 15.24 | 35.94 | 44.68 | 55.42 | 60.26 | 67.10 | 75.00 |
| Sessioni attese (p × richieste valutate) | 0.4 | 3.7 | 36.8 | 363.4 | 725.2 | 1 793.5 | 2 295.6 | 2 739.8 | 3 016.0 | 3 366.9 | 3 750.0 |
| **Porzione di stati nuovi esplorati (%)** | 0.0 % | 0.0 % | 1.1 % | 10.4 % | 21.9 % | 51.0 % | 59.7 % | 71.6 % | 80.5 % | 90.6 % | 100.0 % |
| Richieste valutate | 3 943 | 3 698 | 3 683 | 3 634 | 3 626 | 3 587 | 3 826 | 3 914 | 3 770 | 3 741 | 3 750 |
| Richieste scartate (coda piena) | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

## Tabella 2: al variare delle partite in parallelo N (P<sub>t</sub> = 0.2)

JVM distinte, 50 partite per colonna: al massimo N JVM (una per partita) girano insieme.

| | N=1 | N=2 | N=3 | N=4 |
|---|---:|---:|---:|---:|
| **λ: tasso di invocazione metodi (1/s)** | 373 101 | 325 983 | 329 830 | 297 877 |
| **λ<sub>invivo</sub>: tasso di invocazione metodi in-vivo (1/s)** | 2.72 | 2.54 | 2.64 | 2.55 |
| **E(T<sub>esecuzione</sub>): tempo di esecuzione di un metodo (µs)** | 10.16 | 12.76 | 12.76 | 17.94 |
| Frequenza metodi annotati/s | 23.24 | 22.80 | 22.61 | 21.32 |
| **Tempo sessione in-vivo, media (ms)** | 25.3 | 33.7 | 31.3 | 44.3 |
| Tempo sessione in-vivo, mediana (ms) | 10.8 | 15.1 | 14.9 | 20.7 |
| Prima sessione di ogni JVM, media (ms) | 145.4 | 190.5 | 191.1 | 271.9 |
| Sessioni successive, media (ms) | 16.6 | 20.9 | 20.4 | 28.3 |
| **Numero di sessioni in-vivo lanciate** | 734 | 659 | 787 | 762 |
| Sessioni per partita | 14.68 | 13.18 | 15.74 | 15.24 |
| Sessioni attese (P<sub>t</sub> × richieste valutate) | 718.4 | 667.6 | 763.0 | 725.2 |
| **Porzione di stati nuovi esplorati (%)** | 21.2 % | 20.5 % | 21.2 % | 21.9 % |
| Richieste valutate | 3 592 | 3 338 | 3 815 | 3 626 |
| Richieste scartate (coda piena) | 0 | 0 | 0 | 0 |

## Confronto con la JVM unica (P<sub>t</sub> = 0.2)

JVM distinte: questa campagna (`tabelle/20261115-203116/`, k=10, seme casuale). JVM unica: `tabelle/20261113-135205/` (tutte le partite in una JVM con un pool di N thread, una sola coda k=16, seed=42).

| | N=1 | N=2 | N=3 | N=4 |
|---|---:|---:|---:|---:|
| λ (1/s), JVM distinte | 373 101 | 325 983 | 329 830 | 297 877 |
| λ (1/s), JVM unica | 151 576 | 126 458 | 94 645 | 63 158 |
| E(T<sub>esecuzione</sub>) (µs), JVM distinte | 10.16 | 12.76 | 12.76 | 17.94 |
| E(T<sub>esecuzione</sub>) (µs), JVM unica | 31.45 | 32.14 | 50.79 | 70.12 |
| Tempo sessione in-vivo, media (ms), JVM distinte | 25.3 | 33.7 | 31.3 | 44.3 |
| Tempo sessione in-vivo, media (ms), JVM unica | 70.0 | 101.4 | 144.2 | 242.5 |
| Sessioni lanciate, JVM distinte | 734 | 659 | 787 | 762 |
| Sessioni lanciate, JVM unica | 595 | 590 | 510 | 517 |

Con JVM distinte λ cala poco al crescere di N (da 373 101 a 297 877/s), con la JVM unica molto di più (da 151 576 a 63 158/s). Il tempo medio di sessione con N=4 è 44.3 ms contro 242.5 ms. Con la JVM unica la coda condivisa scartava richieste da p=0.8 (428 in tutto nella tabella 1); con JVM distinte nessuna.

## Come leggere i valori

- **Tempo sessione in-vivo**: dalla decisione di attivare la suite alla fine del rollback. La prima sessione di ogni JVM è a freddo (caricamento delle classi, compilazione JIT) e dura circa dieci volte le successive: a p=0.2, N=4, 271.9 ms contro 28.3 ms. Con una JVM per partita questo costo si paga 50 volte per corsa, per questo la media scende al crescere di p (a p piccolo quasi ogni sessione è la prima della sua JVM) e la mediana è molto più bassa della media. Le righe "Prima sessione" e "Sessioni successive" separano i due casi.
- **Porzione di stati nuovi esplorati**: stati distinti che hanno avuto una sessione / stati distinti richiesti nella partita, sommati sulle partite.
- **Sessioni attese**: p × richieste valutate, il valore atteso della Binomiale. Con seme casuale per ogni JVM le sessioni lanciate oscillano attorno a questo valore senza scarti sistematici.
- **λ: tasso di invocazione metodi** (frequenza metodi/s): per ogni partita, somma sui thread di chiamate / finestra di attività del thread, poi media sulle partite. Le chiamate fatte dalla suite in-vivo non sono contate. La frequenza dei metodi annotati è calcolata allo stesso modo, contando solo le chiamate a `Level.move`.
- **λ<sub>invivo</sub>: tasso di invocazione metodi in-vivo**: sessioni in-vivo lanciate al secondo, calcolate come frequenza metodi annotati/s × sessioni / chiamate ai metodi annotati, sugli stessi dati della corsa. Corrisponde a λ · P<sub>invivo</sub> con P<sub>invivo</sub> = P<sub>ann</sub> · q · p, dove P<sub>ann</sub> è la frazione delle chiamate che va a un metodo annotato, q la frazione di queste che il governance manager valuta (richieste valutate / chiamate a `Level.move`, circa 0.57) e p la probabilità di attivazione. Con JVM distinte è anche il tasso di sessioni visto da ciascun governance manager.
- **Tempo di esecuzione di un metodo**: tempo inclusivo (comprende i metodi chiamati), pesato sul numero di chiamate. È espresso in **microsecondi**.
- **Richieste scartate**: richieste arrivate quando la coda del governance manager era già piena (k=10). Ogni coda serve solo i 4 fantasmi (Pac-Man non entra in coda), quindi in attesa ci sono al più 3 richieste (massimo osservato: 3) e la coda non si riempie mai.
