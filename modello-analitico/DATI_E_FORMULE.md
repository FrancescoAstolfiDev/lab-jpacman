# Dati e formule del modello analitico (JVM unica, Pac-Man fuori dalla coda)

Questo documento spiega, per ogni grandezza del modello analitico, **da dove viene** (file,
colonna, riga di log o costante del codice), **come si calcola** e **quanto vale** nella corsa
misurata.

## Configurazione

- Campagna `tabelle/20261117-161152`, una corsa:
  `misure/20261117-161152_file-50_paralleli-4_fantasmi_p-0.2_jvm-unica_k-100_seed-32`.
- Comando:

  ```bash
  ./tabelle.sh partite=50 thread=4 p="0.2" n="4" pt=0.2 fantasmi jvm=unica k=100 seed=32
  ```

- **Una sola JVM** esegue le 50 partite, al massimo **N = 4** insieme. Un semaforo con 4 posti
  (`[ReplayPool] partite=50 insieme=4`) fa partire una nuova partita quando un'altra finisce.
- Tutte le partite condividono un solo governance manager: una coda FIFO di **k = 100** posti
  con attesa, un solo servente in-vivo, una sessione alla volta per tutta la JVM.
- Parametri: p = 0,2, seed = 32. GROUCHO è la punta di `feature/history-gm`; la riga di avvio
  nel log è `activation: probability 0.2 seed=32, queue k=100 with waiting`.
- **Pac-Man non entra nella coda.** Dal 17/11 `AbstractJPacmanGovernanceManager.runInvivoTestingSession`
  applica `shouldEvaluate` prima della coda. Le mosse di Pac-Man eseguono subito `Level.move` e
  aspettano solo le sessioni della **propria** partita, che tengono il `moveLock` del suo livello.

Script: `modello-analitico/analisi_jvm_unica.py`, che scrive `risultati_jvm_unica.json`.

Le versioni precedenti di questo file restano disponibili:
- `DATI_E_FORMULE_jvm_distinte.md`: campagna del 15/11, JVM distinte.
- `DATI_E_FORMULE_jvm_unica_20261113.md`: campagna del 13/11, JVM unica.

> **Attenzione**: in **entrambe** le campagne precedenti anche Pac-Man passava dalla coda. Nel
> 15/11 le righe della coda sono 2 × (fantasmi + Pac-Man), e nel 13/11 `accodate` è uguale a
> fantasmi + Pac-Man. Le parti di quei documenti che dicono il contrario sono sbagliate.

---

## 0. Verifica della configurazione

| Verifica | Come | Risultato |
|---|---|---|
| una sola JVM | un solo avvio dell'agent GROUCHO, log unico in `partite/jvm-m01/partita.log` | ✔ |
| partite riuscite | colonna `esito` di `fantasmi_jvm=unica_k=100_p=0.2_seed=32.csv` | 50 su 50 `ok` |
| partite contemporanee | finestre dei thread `partita-*` sull'orologio comune (`tutti-thread.csv`) | massimo 4; 4 attive l'**84 %** del tempo, 3 il 13 %, 2 o meno il 3 %; media **3,81** |
| solo i fantasmi in coda | `[Coda] … enqueued=2074` contro le chiamate a `Level.move` (`tutti-metodi.csv`) | **2 074 = chiamate dei fantasmi**; le 4 753 di Pac-Man non sono in coda |
| coda massima | righe `queued: n/100` | 14 (≤ 16 fantasmi), 0 scartate |
| generatore | test della Binomiale (§ 6.1) | z = 0,26 ✔ |

---

## 1. Dati grezzi (livello 0)

| File | Contenuto | Uso |
|---|---|---|
| `tutti-metodi.csv` | `partita, thread, metodo, chiamate, tempoTotaleNs` | C, R, A |
| `tutti-thread.csv` | `partita, thread, chiamate, chiamateInSessione, primaMs, ultimaMs` (orologio comune) | T, durate delle partite, tempo di pensiero |
| `durate.txt` | durata τ di ogni sessione (riga `in-vivo session: durationMs=`) | E[τ], E[τ²] |
| `partite/<id>/durate.txt` | le sessioni della partita | U_own (§ 4.4) |
| `partite/<id>/richieste.tsv` | `attivata <true/false> <stato>` (dalle righe `state: … -> activated: …`) | richieste, stati, copertura |
| `partite/jvm-m01/partita.log` | log della JVM | righe `queued: n/100`, `[Coda] k=100 wait=true enqueued=… dropped=… served=…` |
| `tabelle/20261117-161152/misure/p=0.2,paralleli=4.txt` | riepilogo `chiave=valore` | λ, λ_ann, P_A = λ_ann / λ, q |

Dal 17/11 GROUCHO scrive i messaggi in inglese. Gli script li leggono in entrambe le lingue.

**Come si riconoscono i thread:**
- **fantasma:** thread `pool-*-thread-1` che chiama `Level$NpcMoveTask.run()`, 200 thread
  (50 partite × 4);
- **Pac-Man:** thread `partita-<n>`;
- **condivisi:** `main` e `AWT-EventQueue-1`, con le chiamate divise tra le partite.

---

## 2. Costanti e parametri

| Simbolo | Valore | Origine |
|---|---|---|
| Z_B,C,I | **274,5 ms** | 250 + U{0…49} (codice dei fantasmi); misurato **276,9** (mediana) |
| Z_P | **224,5 ms** | 200 + U{0…49}; misurato **225,8** |
| Z_pac | **100 ms** | `sleep` in `ReplayMoves.java` |
| k | **100** | `queued: n/100` |
| N | **4** | partite insieme |
| clienti in coda | **4N = 16 fantasmi** (12 B/C/I + 4 Pinky) | Pac-Man escluso |
| EX | **5,99 ms** | tarato sulla JVM unica del 13/11, corsa p = 10⁻⁴, N = 4 (R di Pac-Man senza sessioni) |
| S_v | **0,29 ms** | tarato sulla stessa corsa (MVA che riproduce R dei fantasmi = 6,28 ms) |

La campagna ha una sola corsa, quindi EX e S_v non si possono tarare qui. Si usano i valori del
13/11, con la stessa configurazione di JVM e N, salvati in `risultati_jvm_unica_20261113.json`.
Il GROUCHO di allora era diverso: è una delle fonti d'incertezza delle previsioni (§ 6).

---

## 3. Grandezze misurate (livello 1)

### 3.1 Chiamate e tempi di `Level.move`

| Grandezza | Formula | Valore |
|---|---|---|
| C_g, chiamate dei fantasmi | Σ `chiamate` sui thread dei fantasmi | **2 074** |
| C_pac, chiamate di Pac-Man | Σ `chiamate` sui thread `partita-*` | **4 753** |
| R_g, tempo di risposta dei fantasmi | Σ `tempoTotaleNs` / C_g | **394,0 ms** ± 33,2 (IC 95 %) |
| R_pac, tempo di risposta di Pac-Man | Σ `tempoTotaleNs` / C_pac | **21,1 ms** ± 4,0 |
| R su tutte le chiamate | (R_g C_g + R_pac C_pac) / (C_g + C_pac) | 134,4 ms |
| A, calcolo della mossa di un fantasma | Σ tempo di `Ghost.nextMove` / Σ chiamate | **361,8 ms** |

L'IC 95 % è calcolato sulle 50 partite con lo stimatore del rapporto (§ 7).

### 3.2 Tempi di osservazione

| Grandezza | Formula | Valore |
|---|---|---|
| T, durata della corsa | max(`ultimaMs`) − min(`primaMs`) sui thread `partita-*` | **151,4 s** |
| Σ D, somma delle durate delle partite | Σ (`ultimaMs` − `primaMs`) | 577,0 s |
| durata media di una partita | Σ D / 50 | 11,5 s |

T serve per le grandezze del servente condiviso: throughput e utilizzazione della JVM. Σ D serve
per le grandezze per partita, come U_own.

### 3.3 Sessioni in-vivo

| Grandezza | Valore |
|---|---|
| Sess | **406** |
| E[τ] | **285,3 ms** (mediana 231,9) |
| E[τ²] | 129 387 ms² |
| CV²(τ) | **0,59** |
| residuo E[τ²] / (2E[τ]) | **226,8 ms** |
| prima sessione della JVM | 153,4 ms |

### 3.4 Richieste e stati (`partite/<id>/richieste.tsv`)

| Grandezza | Valore |
|---|---|
| R_val, richieste valutate | **2 007** |
| p_eff = Sess / R_val | **0,2023** |
| S_stati, distinti per partita (sommati) | **1 709** (1 379 sull'intera corsa) |
| visite per stato | 1,17 |
| stati coperti | **386** |
| Cov misurata | **22,59 %** |
| sessioni sprecate | **4,9 %** |
| P(stato ripetuto ∣ attivata) / ∣ non attivata | **26,8 %** / 10,6 % |

Delle 2 074 richieste accodate, 67 non sono state valutate: erano mosse chieste a partita ferma.

### 3.5 Coda (`partite/jvm-m01/partita.log`)

| Grandezza | Formula | Valore |
|---|---|---|
| W_mis, richieste davanti all'arrivo | media di (n − 1) sugli arrivi | **3,07** |
| massimo in attesa | max(n − 1) | **13** (coda massima 14) |
| B ≥ | quota di arrivi con almeno una richiesta davanti | **64,1 %** |
| scartate | `dropped` | **0** |

### 3.6 Riepilogo della corsa (`misure/p=0.2,paralleli=4.txt`)

| Chiave | Valore |
|---|---|
| `freq` (λ, per partita) | 55 633 /s |
| `freqAnnotati` (λ_ann) | 12,668 /s |
| `chiamate` (corsa intera) | 80 291 573, cioè 1,61 milioni per partita |
| `chiamateAnnotati` | 6 827 (fantasmi + Pac-Man) |
| P_A = `freqAnnotati` / `freq` | **2,277 · 10⁻⁴** |
| `invocati` | 140 metodi di JPacman |
| `tempoMetodoUs` | 75,84 µs |

---

## 4. Leggi operazionali (livello 2)

### 4.1 Throughput dell'intera JVM

Throughput = completamenti / tempo di osservazione. Si dividono le chiamate completate a
`Level.move` (§ 3.1) e le sessioni (§ 3.3) per la durata della corsa T = 151,4 s (§ 3.2):
- **X_g**: chiamate dei fantasmi completate al secondo, cioè richieste servite dalla coda;
- **X_pac**: chiamate di Pac-Man al secondo;
- **X_t**: sessioni in-vivo al secondo.

Sono tassi dell'intera JVM, cioè di tutte le partite attive insieme, non di una partita.

$$X_g = \frac{2074}{151{,}4\ \text{s}} = 13{,}70\ /\text{s},\qquad X_{pac} = \frac{4753}{151{,}4} = 31{,}39\ /\text{s},\qquad X_t = \frac{406}{151{,}4} = 2{,}68\ /\text{s}$$

### 4.2 Rapporti di visita e flusso forzato

| Classe | coda e valutazione | sessione | esecuzione |
|---|---|---|---|
| fantasma | 1 | p | 1 |
| Pac-Man | **0** | 0 | 1 |

Flusso forzato: X_t = p_eff · X_g = 0,2023 × 13,70 = **2,77 /s**, contro 2,68 misurati. Lo scarto
del 3 % viene dalle 67 richieste accodate a partita ferma.

### 4.3 Decomposizione del tasso di sessioni

Il flusso d'ingresso è λ = `freq`, il tasso di invocazione di **tutti** i metodi. P_A è la
probabilità che una generica invocazione sia del metodo annotato, e va presa **in frequenza**,
sullo stesso flusso λ, così che λ · P_A = λ_ann:

$$P_A = \frac{\lambda_{ann}}{\lambda} = \frac{12{,}668}{55\,633{,}2} = \mathbf{2{,}277\cdot10^{-4}}$$

Delle invocazioni annotate entra in coda e viene valutata solo la quota q (i fantasmi a partita in
corso; Pac-Man non entra in coda), e ognuna attiva una sessione con probabilità P_T = p:

$$q = \frac{R_{val}}{C_{ann}} = \frac{2007}{6827} = 0{,}294$$

$$\lambda_{invivo} = \lambda\,P_A\,q\,P_T = 55\,633{,}2\times2{,}277\cdot10^{-4}\times0{,}294\times0{,}2 = \mathbf{0{,}745}\ /\text{s per partita}$$

| | Valore |
|---|---|
| λ_invivo del modello (P_T = p = 0,2) | **0,745 /s** |
| λ_invivo con p_eff = 0,2023 | 0,753 /s |
| λ_invivo misurato (`freqAnnotati` · Sess / C_ann) | **0,753 /s** (−1,1 %) |
| P_invivo = P_A · q · p (probabilità che un'invocazione generica lanci una sessione) | 1,34 · 10⁻⁵ |

Valori di P_A da **non** usare con λ = `freq`:
- **1 / 140 = 7,14 · 10⁻³** (metodi annotati / metodi distinti invocati): è una quota di
  metodi, non di invocazioni, e darebbe λ_invivo ≈ 23 /s, trenta volte il misurato.
- **6 827 / 80 291 573 = 8,50 · 10⁻⁵** (rapporto sulle chiamate): non è coerente con `freq`,
  che è la media per partita della somma, sui thread, di chiamate / finestra del thread: i
  thread hanno finestre diverse, quindi il rapporto tra chiamate non è il rapporto tra
  frequenze. Con questo valore λ · P_A = 4,73 /s invece di 12,668.

Forma equivalente: si prende come flusso d'ingresso direttamente λ_ann = 12,668 /s con P_A = 1;
il risultato è lo stesso.

### 4.4 Utilizzazione

Servente condiviso:

$$U_\tau = \frac{\sum\tau}{T} = \frac{406\times285{,}3\ \text{ms}}{151{,}4\ \text{s}} = \mathbf{0{,}765},\qquad
U = U_\tau + S_vX_g = 0{,}769$$

Frazione di tempo in cui **la partita di un Pac-Man** è in sessione, cioè il suo `moveLock` è
occupato:

$$U_{own} = \frac{\sum_{\text{partite}}\sum\tau_{\text{partita}}}{\sum D} = \frac{115{,}8\ \text{s}}{577{,}0\ \text{s}} = \mathbf{0{,}201}\ \approx\ U_\tau / N$$

### 4.5 Little e legge del tempo di risposta interattivo

- Little: fantasmi in coda o in servizio = X_g · R_g = 13,70 × 0,394 = **5,4** su 16.
- Legge interattiva, fantasmi: X_g = 12 / (274,5 + A + R_g) + 4 / (224,5 + A + R_g) =
  **15,7 /s** (misurato 13,7).
- Legge interattiva, Pac-Man: X_pac = 4 / (100 + R_pac) = **33,0 /s** (misurato 31,4).

Le leggi danno valori più alti dei misurati perché ci sono 4 partite attive solo l'84 % del
tempo (in media 3,81).

---

## 5. Parametri d'ingresso del modello

| Ingresso | Valore | Origine |
|---|---|---|
| A | 361,8 ms | misurato (§ 3.1) |
| E[τ], E[τ²] | 285,3 ms, 129 387 ms² | misurati (§ 3.3) |
| EX, S_v | 5,99 ms, 0,29 ms | tarati il 13/11 (§ 2) |
| λ, P_A = λ_ann / λ | 55 633 /s, 2,277 · 10⁻⁴ | misurati, in frequenza (§ 4.3) |
| q, P_T = p | 0,294, 0,2 | § 4.3 |
| E[S_g] = S_v + pE[τ] | **57,3 ms** | derivato |
| E[S_g²] = S_v² + 2pS_vE[τ] + pE[τ²] | 25 910 ms² | derivato |

---

## 6. Formule del modello e confronto (livello 3)

### 6.1 Attivazione

$$E[\text{Sess}] = p\,R_{val} = 401{,}4 \pm 35{,}1\ (\text{IC 95\%}),\qquad z = \frac{406-401{,}4}{\sqrt{2007\cdot0{,}2\cdot0{,}8}} = \mathbf{0{,}26}$$

Le sessioni sono compatibili con la Binomiale.

### 6.2 Copertura e sessioni sprecate

$$E[\text{Cov}] = \frac{1}{S_{stati}}\sum_s\left[1-(1-p_{eff})^{n_s}\right],\qquad
E[\text{Spr}] = \text{Sess} - \sum_s\left[1-(1-p_{eff})^{n_s}\right]$$

| | per visita | per episodio | misurato |
|---|---|---|---|
| copertura | 22,98 % ± 1,97 | 20,47 % | **22,59 %** |
| spreco | 3,3 % | 13,8 % | **4,9 %** |

La misura sta tra le due versioni, vicina a quella per visita: le ripetizioni indotte dalla
sessione pesano meno che nel 13/11.

### 6.3 Rete chiusa dei fantasmi: MVA a due classi

| Classe | Clienti | Ritardo | Domanda |
|---|---|---|---|
| c = 1, B/C/I | 3N = 12 | Z_1 = 274,5 + A + EX | E[S_g] |
| c = 2, Pinky | N = 4 | Z_2 = 224,5 + A + EX | E[S_g] |

Per ogni n da (0, 0) a (12, 4):

$$R_c(n) = D + \sum_j\Big[D\big(Q_j(n-e_c)-U_j(n-e_c)\big) + U_j(n-e_c)\frac{E[S_g^2]}{2E[S_g]}\Big],\qquad X_c = \frac{n_c}{Z_c+R_c},\qquad R_g^{mis} = R_c + EX$$

La versione esponenziale usa R_c = D(1 + Σ_j Q_j).

| Uscita | Misurato | MVA esponenziale | MVA con residuo |
|---|---|---|---|
| R_g (ms) | **394,0** ± 33,2 | 330,8 (−16 %) | 580,6 (+47 %) |
| X_g (/s) | 13,70 | 16,77 | 13,29 (−3 %) |
| U_τ | 0,765 | 0,957 | **0,758** (−1 %) |
| W all'arrivo | 3,07 | 3,72 | 6,09 |

La versione con residuo prevede bene throughput e utilizzazione, ma sovrastima l'attesa. Quella
esponenziale sottostima R di poco, ma sovrastima l'utilizzazione. La misura di R sta tra le due.

### 6.4 Tempo di risposta di Pac-Man

Pac-Man non è in coda. Aspetta solo se la sua partita è in sessione, con probabilità U_own, e in
quel caso aspetta il residuo della sessione:

$$R_{pac} = EX + U_{own}\,\frac{E[\tau^2]}{2E[\tau]},\qquad U_{own} = \frac{X_g}{N}\,p\,E[\tau]$$

| Versione | Calcolo | Valore |
|---|---|---|
| U_own dalla MVA | 5,99 + 0,190 × 226,8 | 49,0 ms |
| U_own misurata | 5,99 + 0,201 × 226,8 | 51,5 ms |
| **misurato** | | **21,1 ± 4,0 ms** |

**La formula sovrastima di circa 2,4 volte.** Con JVM distinte (15/11) era entro il 10–20 %, ma
in quella campagna Pac-Man era in coda e il buon accordo era in parte casuale. Il tempo misurato
corrisponde a una probabilità effettiva di trovare il `moveLock` occupato di circa 0,07, non 0,20.
Ho verificato in GROUCHO che τ è misurata tutta dentro il `moveLock` (da `evaluateActivation`
fino al rollback, dentro `synchronized (moveLock(level))`). Restano due ipotesi da verificare:
- gli arrivi di Pac-Man non sono indipendenti dalle sessioni: dopo un'attesa riparte subito e
  dorme 100 ms, quindi tende a cadere fuori dalla sessione successiva;
- la partita di Pac-Man non è sempre in gioco quando ci sono sessioni.

Rispetto al 13/11, con Pac-Man in coda e la stessa JVM unica, R_pac scende da **122 a 21 ms**.

### 6.5 Modello aperto M/G/1 (arrivi dei soli fantasmi)

$$\lambda = \frac{C_g}{T} = 13{,}70\ /\text{s},\qquad \rho = \lambda E[S_g] = \mathbf{0{,}785},\qquad
R = E[S_g] + \frac{\lambda E[S_g^2]}{2(1-\rho)} + EX = \mathbf{890\ ms}\quad(\text{misurato }394)$$

Il modello aperto sovrastima di 2,3 volte. In media 5,4 dei 16 fantasmi sono fermi in coda e non
generano richieste: il modello chiuso ne tiene conto, quello aperto no.

### 6.6 Vincolo di impercettibilità

$$\frac{Z_{pac}+R_{pac}(p)}{Z_{pac}+EX} - 1 \le \delta$$

R_pac(p) viene dalla formula del § 6.4 con U_own dalla MVA, e con A ed E[τ] di questa corsa:

| N | δ = 5 % | δ = 10 % | δ = 20 % |
|---|---|---|---|
| 4 | 0,013 | **0,028** | 0,063 |

Misurato a p = 0,2: (100 + 21,1) / (100 + 5,99) − 1 = **14,3 %**. Il modello prevede il 40 %, ed
è quindi molto prudente per la sovrastima del § 6.4. Il riferimento senza sessioni (EX) viene dal
13/11, perché questa campagna non ha una corsa a p piccolo.

---

## 7. Validazione

**IC 95 % di R** (stimatore del rapporto sulle n = 50 partite):

$$\hat R = \frac{\sum t_i}{\sum c_i},\qquad SE = \frac{1}{\bar c}\sqrt{\frac{\sum(t_i-\hat Rc_i)^2}{n(n-1)}},\qquad \hat R\pm t_{0,975;49}\,SE$$

| Formula | Esito |
|---|---|
| leggi operazionali (flusso forzato, Little, U ≤ 1, coda ≤ 16) | ✔ |
| λ_invivo = λ P_A q p, con P_A in frequenza | ✔ (−1,1 %) |
| Binomiale | ✔ (z = 0,26) |
| copertura per visita / per episodio | ✔ (la misura sta in mezzo) |
| MVA con residuo: X, U | ✔ (entro il 3 %) |
| MVA: R dei fantasmi | in parte: la misura sta tra le due versioni (−16 % / +47 %) |
| formula di Pac-Man | ✗ (sovrastima 2,4 volte) |
| M/G/1 | ✗ (sovrastima 2,3 volte) |

---

## 8. Confronto con le campagne precedenti (p = 0,2, N = 4)

| | JVM distinte (15/11) | JVM unica (13/11) | **JVM unica (17/11)** |
|---|---|---|---|
| Pac-Man in coda | sì | sì | **no** |
| k, seed | 10, casuale | 16, 42 | 100, 32 |
| R fantasmi (ms) | 23,9 | 251,1 | **394,0** |
| R Pac-Man (ms) | 9,7 | 121,7 | **21,1** |
| A (ms) | 23,3 | 309,3 | 361,8 |
| E[τ] (ms) | 44,3 | 242,5 | 285,3 |
| U_τ servente | 0,109 (per JVM) | 0,635 | 0,765 |
| W all'arrivo | 0,05 | 2,23 | 3,07 |
| scartate | 0 | 1 | 0 |
| copertura | 21,9 % | 19,5 % | 22,6 % |

Tenere Pac-Man fuori dalla coda riduce il suo tempo di quasi 6 volte rispetto al 13/11. I
fantasmi però aspettano di più: le sessioni sono più lunghe, e con k = 100 non si scarta nulla,
quindi la coda si allunga.

---

## 9. Riproduzione

```bash
cd modello-analitico
python3 analisi_jvm_unica.py     # tabelle/20261117-161152 → risultati_jvm_unica.json
```

Per un'altra campagna basta cambiare `T_DIR` nello script. Se la campagna contiene una corsa a
p = 10⁻⁴ con N = 4, conviene ritarare EX e S_v su quella.
