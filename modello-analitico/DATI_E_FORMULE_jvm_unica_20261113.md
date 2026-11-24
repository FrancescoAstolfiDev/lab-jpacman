# Dati e formule del modello analitico (JVM unica)

Questo documento spiega, per ogni grandezza usata nel modello analitico, **da dove viene** (file,
colonna, riga di log o costante del codice), **come si calcola** a partire dalle precedenti e
**quanto vale** nella corsa di esempio **p = 0,2, N = 4**.

Configurazione: **una sola JVM** esegue le N partite con un pool di N thread. Tutte le partite
condividono **un solo governance manager**, cioè una sola coda FIFO di **k = 16** posti (con
attesa) e un solo servente in-vivo, quindi una sola sessione alla volta per tutta la JVM. Il
generatore casuale ha **seed = 42**.

- Campagna: `tabelle/20261113-135205`, 14 corse da 50 partite, sessione `fantasmi`.
- Corsa di esempio: `misure/20261113-140332_file-50_paralleli-4_fantasmi_p-0.2_jvm-unica_seed-42_k-16`.
- Script dei calcoli: `modello-analitico/analisi_jvm_unica.py`, che scrive `risultati_jvm_unica.json`.
- La versione per JVM distinte (campagna `tabelle/20261115-203116`) è in `DATI_E_FORMULE_jvm_distinte.md`.

> **In questa campagna anche Pac-Man passava dalla coda.** La riga finale del log della JVM
> (`[Coda] … accodate=6264 scartate=1 eseguite=6264`) conta 6 265 richieste. Sono tutte le
> chiamate a `Level.move`: 2 864 dei fantasmi e 3 401 di Pac-Man. Il codice di allora accodava
> ogni chiamata; quello attuale (`shouldEvaluate`, compilato il 15/11) scarta Pac-Man prima della
> coda. Il modello qui sotto ha quindi **tre classi nella stessa coda**.

---

## 0. Catena dei dati

```
misure/<corsa>/...            (file grezzi, livello 0)
        │  analisi_jvm_unica.py: load()
        ▼
grandezze misurate            (livello 1: C, T, R, A, τ, Z, coda, stati)
        │  leggi operazionali
        ▼
grandezze derivate            (livello 2: X, U, V, λ_invivo, copertura, ...)
        │  taratura (EX, S_v) + formule (MVA a tre classi, M/G/1, impercettibilità)
        ▼
previsioni                    (livello 3) ──► confronto con le misure
        │
        ▼
risultati_jvm_unica.json
```

---

## 1. Dati grezzi (livello 0)

La JVM è una sola, ma i file sono divisi per partita: `partite/m01 … m50` contengono richieste e
sessioni di ogni partita. Il log della coda è unico, in `partite/jvm-m01/partita.log`.

| File | Contenuto | Colonne / righe usate |
|---|---|---|
| `tutti-metodi.csv` | chiamate e tempo inclusivo per (partita, thread, metodo) | `partita, thread, metodo, chiamate, tempoTotaleNs` |
| `tutti-thread.csv` | finestra di attività di ogni thread, sull'orologio comune della JVM | `partita, thread, primaMs, ultimaMs` |
| `durate.txt` | durata di ogni sessione in-vivo della corsa (ms) | tutte le righe |
| `partite/<id>/richieste.tsv` | una riga per richiesta valutata: `attivata <true/false> <stato>` | colonne 2 e 3 |
| `partite/jvm-m01/partita.log` | log dell'unica JVM | righe `in coda: n/16`, `richiesta scartata`, riga finale `[Coda] …` |
| `tabelle/20261113-135205/misure/p=0.2,paralleli=4.txt` | riepilogo `chiave=valore` della corsa | `freq, freqAnnotati, chiamate, chiamateAnnotati, sessioni, richieste, invocati` |
| `tabelle/20261113-135205/corse.txt` | elenco delle corse | colonne 1–2 |

**Come si riconoscono i thread:**
- **fantasma:** thread `pool-*-thread-1` che chiama `Level$NpcMoveTask.run()`, 4 per partita;
- **Pac-Man:** thread `partita-<n>`, uno per partita.

I thread `main` e `AWT-EventQueue-1` sono condivisi: compaiono in ogni partita con le chiamate
divise tra le partite (per questo hanno valori frazionari).

---

## 2. Costanti

| Simbolo | Valore | Origine |
|---|---|---|
| Z_B,C,I | **274,5 ms** | 250 + U{0…49}, intervallo di Blinky, Clyde, Inky |
| Z_P | **224,5 ms** | 200 + U{0…49}, intervallo di Pinky |
| Z_pac | **100 ms** | `sleep` fisso tra due mosse in `ReplayMoves.java` |
| k | **16** | denominatore di `in coda: n/16`, dal comando `k=16` |
| N | 4 | partite in parallelo nella JVM |
| clienti della coda | **5N = 20**: 4N = 16 fantasmi + N = 4 Pac-Man | thread che chiamano `Level.move`, tutti accodati |
| p | 0,2 | parametro della corsa |

---

## 3. Grandezze misurate (livello 1)

### 3.1 Chiamate e tempi di `Level.move`

| Grandezza | Formula | Sorgente | Valore |
|---|---|---|---|
| C_g, chiamate dei fantasmi | Σ `chiamate` sui thread dei fantasmi | `tutti-metodi.csv` | **2 864** |
| C_pac, chiamate di Pac-Man | Σ `chiamate` sui thread `partita-*` | `tutti-metodi.csv` | **3 401** |
| R_g, tempo di risposta dei fantasmi | Σ `tempoTotaleNs` / C_g | `tutti-metodi.csv` | **251,1 ms** (IC 95 % ± 37,5) |
| R_pac, tempo di risposta di Pac-Man | Σ `tempoTotaleNs` / C_pac | `tutti-metodi.csv` | **121,7 ms** (IC 95 % ± 15,6) |
| R su tutte le chiamate | (R_g·C_g + R_pac·C_pac) / (C_g + C_pac) | derivata | **180,8 ms** |
| A, calcolo della mossa di un fantasma | Σ tempo di `Ghost.nextMove` / Σ chiamate | `tutti-metodi.csv` | **309,3 ms** |

A è molto più grande che con JVM distinte (23 ms): con 4 partite, cioè circa 20 thread di gioco,
nella stessa JVM, `nextMove` è rallentato dalla contesa (CPU, sincronizzazione, garbage
collector). Già a p = 10⁻⁴ vale 200,6 ms.

### 3.2 Tempo di osservazione

Con una sola JVM tutti i tempi sono sullo stesso orologio, e il servente in-vivo è condiviso per
tutta la corsa. T è quindi la **durata complessiva**, dall'inizio della prima partita alla fine
dell'ultima (thread `partita-*`):

$$T = \max_i(\text{ultimaMs}_i) - \min_i(\text{primaMs}_i) = \mathbf{197{,}5\ s}$$

La somma delle durate delle singole partite (754,6 s) è circa 4T, perché le 4 partite si
sovrappongono.

### 3.3 Sessioni in-vivo

| Grandezza | Formula | Sorgente | Valore |
|---|---|---|---|
| Sess | numero di righe | `durate.txt` | **517** |
| E[τ] | media | `durate.txt` | **242,5 ms** |
| mediana di τ | | `durate.txt` | 189,3 ms |
| E[τ²] | media dei quadrati | `durate.txt` | 95 732 ms² |
| CV²(τ) | E[τ²] / E[τ]² − 1 | derivata | **0,63** |

Con una sola JVM il riscaldamento (la prima sessione, a freddo) si paga una volta sola per corsa,
quindi pesa poco sulla media. Ogni sessione però è più lunga che con JVM distinte (28 ms), per la
contesa tra le partite.

### 3.4 Richieste valutate e stati

Fonte: `partite/<id>/richieste.tsv`.

| Grandezza | Formula | Valore |
|---|---|---|
| R_val, richieste valutate | numero di righe | **2 815** |
| p_eff | Sess / R_val | **0,1837** |
| S_stati, stati distinti | Σ_partite stati distinti | **2 375** |
| stati distinti sull'intera corsa | | 2 004 |
| visite per stato | R_val / S_stati | **1,19** |
| stati coperti | Σ_partite stati con almeno un `true` | **462** |
| Cov misurata | stati coperti / S_stati | **19,45 %** |
| sessioni sprecate | (Sess − stati coperti) / Sess | **10,6 %** |
| P(stato ripetuto ∣ attivata) | coppie consecutive con lo stesso stato dopo un `true` | **40,0 %** |
| P(stato ripetuto ∣ non attivata) | lo stesso dopo un `false` | **7,5 %** |

Le ripetizioni dopo una sessione sono più frequenti che con JVM distinte (26 %): la sessione è
più lunga e la coda più piena, quindi più fantasmi trovano la partita ferma nella stessa
configurazione.

### 3.5 Coda vista all'arrivo

Fonte: righe `in coda: n/16` di `partite/jvm-m01/partita.log`. Una riga con n uguale alla
precedente + 1 è un arrivo che trova n − 1 richieste in attesa.

| Grandezza | Formula | Valore |
|---|---|---|
| W_mis | media di (n − 1) sugli arrivi | **2,23** |
| massimo in attesa | max di (n − 1) | **15** (= k − 1: la coda si riempie) |
| B ≥ | quota di arrivi con n − 1 ≥ 1 | **44,9 %** |
| accodate, scartate | riga finale `[Coda]` | 6 264 e **1** |

Nelle altre corse le richieste scartate sono 0–8 fino a p = 0,7, e **94, 140 e 176** a p = 0,8,
0,9 e 1.

### 3.6 Tempo di pensiero misurato

Per ogni thread di fantasma con almeno 4 mosse:

$$z = \frac{(\text{ultimaMs}-\text{primaMs}) - \text{tempo in NpcMoveTask.run}}{\text{mosse}-1}$$

| Gruppo | Mediana misurata | Valore nominale |
|---|---|---|
| Pinky (z < 250) | **225,9 ms** | 224,5 |
| B, C, I (250 ≤ z < 320) | **275,4 ms** | 274,5 |

### 3.7 Riepilogo della corsa (`tabelle/.../misure/p=0.2,paralleli=4.txt`)

| Chiave | Significato | Valore |
|---|---|---|
| `freq` | λ: chiamate a tutti i metodi al secondo, per partita (media sulle partite) | 63 158 /s |
| `freqAnnotati` | λ_ann: lo stesso, solo `Level.move` | 10,621 /s |
| `chiamate` | chiamate a tutti i metodi di JPacman | 102 799 828 |
| `chiamateAnnotati` | chiamate a `Level.move` (fantasmi + Pac-Man) | 6 265 |
| `richieste` | richieste valutate | 2 815 |
| `sessioni` | sessioni lanciate | 517 |
| `invocati` | metodi distinti di JPacman invocati | 140 |
| `tempoMetodoUs` | tempo medio inclusivo di un metodo | 70,12 µs |

---

## 4. Grandezze derivate con le leggi operazionali (livello 2)

### 4.1 Throughput (X = C / T), per l'intera JVM

$$X_g = \frac{2864}{197{,}5\ \text{s}} = 14{,}50\ /\text{s},\qquad
X_{pac} = \frac{3401}{197{,}5} = 17{,}22\ /\text{s},\qquad
X_t = \frac{517}{197{,}5} = 2{,}62\ /\text{s}$$

Arrivi alla coda: X_g + X_pac = **31,72 /s**.

### 4.2 Rapporti di visita e flusso forzato

Il job di riferimento è una chiamata a `Level.move`. Visite per job:

| Classe | coda e valutazione | sessione | esecuzione |
|---|---|---|---|
| fantasma | 1 | p | 1 |
| Pac-Man | 1 (accodato, non valutato) | 0 | 1 |

Flusso forzato: X_t = p_eff · X_g = 0,1837 × 14,50 = **2,66 /s**, contro 2,62 /s misurati.

### 4.3 Decomposizione del tasso di sessioni

$$P_{ann} = \frac{6265}{102\,799\,828} = 6{,}09\cdot10^{-5},\qquad
q = \frac{\texttt{richieste}}{\texttt{chiamateAnnotati}} = \frac{2815}{6265} = 0{,}449$$

q comprende le 3 401 chiamate di Pac-Man, accodate ma non valutate.

$$\lambda_{invivo} = \lambda_{ann}\cdot q\cdot p_{eff} = 10{,}621\times0{,}449\times0{,}1837 = 0{,}876\ /\text{s per partita}$$

Con 4 partite fa circa 3,5 /s, più di X_t = 2,62 /s, perché `freqAnnotati` si calcola sulla
finestra di ogni thread, più corta della durata della corsa.

Con la JVM unica il prodotto λ · P_ann (3,85 /s) **non** coincide con λ_ann (10,62 /s): i
thread condivisi (`main`, AWT) fanno molte chiamate, divise tra le partite, e pesano in modo
diverso sulle due medie. Per questo si usa la forma con λ_ann.

### 4.4 Utilizzazione del servente condiviso

$$U_\tau = \frac{\sum\tau}{T} = \frac{517\times242{,}5\ \text{ms}}{197{,}5\ \text{s}} = \mathbf{0{,}635},\qquad
U = U_\tau + S_v\,X_g = 0{,}635 + 0{,}288\ \text{ms}\times14{,}50\ /\text{s} = 0{,}639$$

Il servente è occupato quasi due terzi del tempo; a p = 1 si arriva a U_τ = 0,97.

### 4.5 Legge di Little e legge del tempo di risposta interattivo

**Little.** Thread in coda o in servizio:
- fantasmi: X_g · R_g = 14,50 × 0,251 = **3,6** (su 16);
- tutti: 31,72 × 0,181 = **5,7** (su 20).

**Legge del tempo di risposta interattivo**, X = Σ_c K_c / (Z_c + R):

$$X_g = \frac{12}{274{,}5+309{,}3+251{,}1} + \frac{4}{224{,}5+309{,}3+251{,}1} = 14{,}37 + 5{,}10 = 19{,}5\ /\text{s}\quad(\text{misurato }14{,}5)$$

$$X_{pac} = \frac{4}{100+121{,}7} = 18{,}0\ /\text{s}\quad(\text{misurato }17{,}2)$$

Lo scarto sui fantasmi è più grande che con JVM distinte. T comprende l'avvio e la chiusura di
ogni partita, e con 50 partite che si alternano su 4 posti i fantasmi non sono sempre tutti
attivi.

---

## 5. Parametri del modello

### 5.1 EX: esecuzione di `Level.move` (misurato)

Nella corsa p = 10⁻⁴ (N = 4) non ci sono sessioni e la coda è quasi vuota (W = 0,04). La
richiesta di Pac-Man non viene valutata, quindi il suo tempo è la sola esecuzione:

$$EX = R_{pac}(p=10^{-4}) = \mathbf{5{,}99\ ms}$$

Con JVM distinte era 1,35 ms: anche l'esecuzione rallenta per la contesa.

### 5.2 S_v: valutazione di una richiesta di un fantasma (tarato)

Si cerca per bisezione il valore per cui la MVA (§ 6.5) riproduce R_g = 6,28 ms della stessa
corsa: **S_v = 0,29 ms**. Dopo la taratura resta fisso per tutte le altre corse.

### 5.3 Ingressi per corsa

A, E[τ] ed E[τ²] si misurano su ogni corsa (§ 3.1 e § 3.3).

---

## 6. Formule del modello (livello 3)

### 6.1 Attivazione (politica C0)

$$\text{Sess}\sim\text{Bin}(R_{val},p):\quad E = 0{,}2\times2815 = 563 \pm 41{,}6\ (\text{IC 95\%}),\qquad
z = \frac{517-563}{\sqrt{2815\cdot0{,}2\cdot0{,}8}} = \mathbf{-2{,}17}$$

Le sessioni misurate sono **fuori** dall'IC 95 %. Con seed = 42 e un solo generatore condiviso da
tutte le partite, la sequenza delle estrazioni è fissa: lo scarto viene da quella sequenza
particolare, non dal caso. È uno dei motivi per cui la campagna successiva usa un seme casuale
per JVM.

### 6.2 Copertura degli stati

$$E[\text{Cov}] = \frac{1}{S_{stati}}\sum_s\left[1-(1-p_{eff})^{n_s}\right]$$

| Versione | Copertura |
|---|---|
| per visita (limite superiore) | **21,04 %** ± 1,6 |
| per episodio (limite inferiore) | **18,71 %** |
| misurata | **19,45 %** |

### 6.3 Sessioni sprecate

$$E[\text{Spr}] = \text{Sess} - \sum_s\left[1-(1-p_{eff})^{n_s}\right]$$

| Versione | Spreco |
|---|---|
| per visita | **3,3 %** |
| per episodio | **14,0 %** |
| misurato | **10,6 %** |

### 6.4 Tempo di servizio alla coda

| Classe | E[S] | E[S²] |
|---|---|---|
| fantasma | S_v + pE[τ] = 0,29 + 0,2 × 242,5 = **48,8 ms** | S_v² + 2pS_vE[τ] + pE[τ²] = 19 174 ms² |
| Pac-Man | ≈ **0** (accodato ma non valutato) | ≈ 0 |

Residuo della sessione: E[τ²] / (2E[τ]) = **197,4 ms**.

### 6.5 Rete chiusa della JVM: MVA a tre classi

| Classe | Clienti | Tempo di ritardo | Domanda |
|---|---|---|---|
| c = 1, Blinky/Clyde/Inky | 3N = 12 | Z_1 = 274,5 + A + EX | D_1 = E[S_g] |
| c = 2, Pinky | N = 4 | Z_2 = 224,5 + A + EX | D_2 = E[S_g] |
| c = 3, Pac-Man | N = 4 | Z_3 = 100 + EX | D_3 = 0 |

Per ogni vettore di popolazione n, da (0, 0, 0) a (12, 4, 4):

$$R_c(n) = D_c + \sum_j D_j\,Q_j(n-e_c)\qquad\text{(esponenziale)}$$

$$R_c(n) = D_c + \sum_j\Big[D_j\big(Q_j(n-e_c)-U_j(n-e_c)\big) + U_j(n-e_c)\,\frac{E[S_j^2]}{2E[S_j]}\Big]\qquad\text{(con residuo)}$$

$$X_c(n) = \frac{n_c}{Z_c + R_c(n)},\qquad Q_c = X_cR_c,\qquad U_c = X_cD_c$$

Il tempo di risposta misurato di ogni classe è R_c + EX.

| Uscita | Misurato | MVA esponenziale | MVA con residuo |
|---|---|---|---|
| R_g (ms) | **251,1** ± 37,5 | 256,3 | 474,3 |
| R_pac (ms) | **121,7** ± 15,6 | 242,3 | 466,1 |
| X_g (/s) | 14,50 | 19,35 | 15,31 |
| X_pac (/s) | 17,22 | 11,69 | 7,07 |
| U_τ | 0,635 | 0,938 | 0,742 |
| W all'arrivo | 2,23 | 5,89 | 8,86 |

**Lettura dei risultati**
- La MVA esponenziale riproduce R dei fantasmi (+2 %), ma sovrastima U_τ e W.
- La versione con residuo sovrastima tutti i tempi di quasi 2 volte.
- **Nessuna delle due** spiega il tempo di Pac-Man, che è la metà di quello dei fantasmi. In una
  coda FIFO condivisa, con domanda di Pac-Man nulla, il modello dà a tutte le classi la stessa
  attesa.

Ipotesi da verificare: la coda non è servita in ordine rigoroso. Le richieste di Pac-Man, che
non vengono valutate, potrebbero uscire prima, oppure il thread che serve le sessioni potrebbe
servire nel frattempo le chiamate di altre partite. Il modello resta inoltre limitato dal fatto
che la coda finita (k = 16 su 20 clienti) non è rappresentata.

### 6.6 Modello aperto M/G/1 (confronto)

Arrivi di tutte le chiamate a `Level.move` trattati come poissoniani, λ = (C_g + C_pac) / T =
31,72 /s, con una frazione f_g = 2864/6265 = 0,457 di fantasmi:

$$E[S] = f_g\,E[S_g] = 22{,}3\ \text{ms},\qquad E[S^2] = f_g\,E[S_g^2] = 8765\ \text{ms}^2,\qquad \rho = \lambda E[S] = \mathbf{0{,}71}$$

$$R = E[S] + \frac{\lambda E[S^2]}{2(1-\rho)} + EX = \mathbf{503\ ms}\quad(\text{misurato, tutte le chiamate: }181)$$

Il modello aperto sovrastima di 2,8 volte. Ignora che i 20 thread in coda smettono di generare
richieste (in media ce ne sono 5,7 fermi, § 4.5). Da p = 0,5 dà ρ ≥ 1 (instabile), mentre il
sistema reale resta stabile.

### 6.7 Vincolo di impercettibilità

$$\frac{Z_{pac}+R_{pac}(N,p)}{Z_{pac}+R_{pac}(N,0)} - 1 \le \delta$$

R_pac(N, p) è preso dalla MVA con residuo, con A ed E[τ] della corsa p = 0,2. p_max si trova per
bisezione:

| N | δ = 5 % | δ = 10 % | δ = 20 % |
|---|---|---|---|
| 4 | 0,004 | **0,008** | 0,015 |

Verifica sulle misure (N = 4, riferimento p = 10⁻⁴): il ciclo di Pac-Man si allunga del
**10,8 %** a p = 0,01, del 52 % a p = 0,1 e del 109 % a p = 0,2. Il limite reale con δ = 10 % è
quindi intorno a p = 0,01, in accordo con il modello (0,008).

Con JVM distinte il limite sale a circa 0,22: separare le JVM toglie la coda condivisa.

---

## 7. Validazione

| Strumento | Formula | Uso |
|---|---|---|
| errore relativo | e = (previsto − misurato) / misurato | per ogni corsa |
| errore medio (MAPE) | (1/n) Σ \|e\| | sintesi su più corse |
| IC 95 % di R | stimatore del rapporto sulle 50 partite | il modello è in accordo se cade nell'IC |
| test della Binomiale | z del § 6.1 | verifica del generatore (qui fallisce: seed fisso) |
| controlli di coerenza | flusso forzato, Little, U ≤ 1, attesa ≤ k − 1 | verifica delle misure (§ 4) |

**IC 95 % di R.** Per ogni partita i si hanno il tempo totale t_i e le chiamate c_i:

$$\hat R = \frac{\sum t_i}{\sum c_i},\qquad e_i = t_i-\hat Rc_i,\qquad SE = \frac{1}{\bar c}\sqrt{\frac{\sum e_i^2}{n(n-1)}},\qquad \hat R\pm t_{0,975;49}\cdot SE$$

Esempio: R_g = 251,1 ± 37,5 ms, R_pac = 121,7 ± 15,6 ms. La MVA esponenziale (256,3) è
nell'intervallo per i fantasmi; per Pac-Man nessuna versione lo è.

---

## 8. Tutte le corse (misure principali)

| p | N | R_g (ms) | R_pac (ms) | A (ms) | T (s) | Sess | U_τ | scartate | max in attesa |
|---|---|---|---|---|---|---|---|---|---|
| 10⁻⁴ | 4 | 6,3 | 6,0 | 200,6 | 87,7 | 0 | 0,00 | 0 | 3 |
| 10⁻³ | 4 | 7,3 | 5,3 | 181,3 | 89,9 | 3 | 0,01 | 2 | 15 |
| 10⁻² | 4 | 32,1 | 17,4 | 186,5 | 93,4 | 29 | 0,11 | 0 | 15 |
| 0,1 | 4 | 129,3 | 60,7 | 267,4 | 132,3 | 212 | 0,41 | 0 | 14 |
| 0,2 | 4 | 251,1 | 121,7 | 309,3 | 197,5 | 517 | 0,63 | 1 | 15 |
| 0,5 | 4 | 349,7 | 187,7 | 247,6 | 217,4 | 1 547 | 0,84 | 5 | 15 |
| 0,6 | 4 | 450,8 | 295,1 | 243,4 | 236,0 | 1 938 | 0,90 | 2 | 15 |
| 0,7 | 4 | 667,8 | 415,5 | 266,9 | 277,5 | 2 146 | 0,94 | 8 | 15 |
| 0,8 | 4 | 975,3 | 723,5 | 355,9 | 371,4 | 2 817 | 0,96 | 94 | 15 |
| 0,9 | 4 | 1 196,2 | 1 004,0 | 445,9 | 446,8 | 3 290 | 0,97 | 140 | 15 |
| 1 | 4 | 1 083,6 | 855,5 | 280,3 | 379,5 | 3 600 | 0,97 | 176 | 15 |
| 0,2 | 1 | 22,2 | 9,4 | 193,3 | 291,5 | 595 | 0,14 | 0 | 3 |
| 0,2 | 2 | 57,3 | 26,9 | 117,4 | 193,5 | 590 | 0,31 | 0 | 8 |
| 0,2 | 3 | 119,8 | 55,6 | 207,7 | 159,4 | 510 | 0,46 | 0 | 13 |

**Cosa si legge**
- Con N = 1 il massimo in attesa è 3, come con JVM distinte.
- Al crescere di N il tempo dei fantasmi cresce di 11 volte (da 22 a 251 ms), perché tutte le
  partite si mettono in fila allo stesso servente.
- Con JVM distinte, a p = 0,2, il tempo dei fantasmi va da 9,9 a 23,9 ms.

---

## 9. Riproduzione

```bash
cd modello-analitico
python3 analisi_jvm_unica.py     # misure/ (campagna 20261113-135205) → risultati_jvm_unica.json
```

La MVA a tre classi con popolazione (12, 4, 4) ha 325 stati; lo script impiega circa 30 s.
