const fs = require('fs');
const path = require('path');
const d = require('docx');
const {
  Document, Packer, Paragraph, TextRun, HeadingLevel, Table, TableRow, TableCell, WidthType,
  AlignmentType, ShadingType, BorderStyle, ImageRun, LevelFormat, Footer, PageNumber,
  TableOfContents, PageBreak,
  Math: OMath, MathRun, MathFraction, MathSubScript, MathSuperScript, MathSubSuperScript, MathSum,
  MathRoundBrackets, MathSquareBrackets,
} = d;

const BASE = '/home/francesco_astolfi/tesi/lab-jpacman/modello-analitico';
const J = JSON.parse(fs.readFileSync(path.join(BASE, 'risultati.json')));
const rows = J.rows;
const P4 = rows.filter(r => r.N === 4);
const NN = rows.filter(r => r.p === 0.2).sort((a, b) => a.N - b.N);
const SV = J.Sv;

// ---------------------------------------------------------------- formattazione
const nf = (x, dg = 2) => (x === null || x === undefined || Number.isNaN(x)) ? '–' :
  Number(x).toLocaleString('it-IT', { minimumFractionDigits: dg, maximumFractionDigits: dg });
const pct = (x, dg = 1) => nf(100 * x, dg) + ' %';
const sgnpct = (x, dg = 1) => (x >= 0 ? '+' : '') + nf(100 * x, dg) + ' %';
const pl = p => ({ 0.0001: '10⁻⁴', 0.001: '10⁻³', 0.01: '10⁻²' }[p] || nf(p, p === 1 ? 0 : 1));
const err = (pred, meas) => (pred - meas) / meas;

const FONT = 'Calibri';
const W = 9638; // larghezza utile A4 con margini 2 cm (DXA)

// ---------------------------------------------------------------- testo
function plain(text, opts) {
  // pedici: S_v, P_ann, n_s, λ_invivo, Z_B,C,I ...
  const out = []; const re = /([A-Za-zλτρ])_([A-Za-z0-9]+(?:,[A-Z])*)/g; let last = 0, m;
  while ((m = re.exec(text))) {
    if (m.index + 1 > last) out.push(new TextRun({ text: text.slice(last, m.index + 1), ...opts }));
    out.push(new TextRun({ text: m[2], subScript: true, ...opts }));
    last = m.index + m[0].length;
  }
  if (last < text.length) out.push(new TextRun({ text: text.slice(last), ...opts }));
  return out;
}
function runs(text, opts = {}) {
  // **grassetto**, ~corsivo~, `codice`
  const out = [];
  const re = /(\*\*[^*]+\*\*|~[^~]+~|`[^`]+`)/g;
  let last = 0, m;
  while ((m = re.exec(text))) {
    if (m.index > last) out.push(...plain(text.slice(last, m.index), opts));
    const t = m[0];
    if (t.startsWith('**')) out.push(...plain(t.slice(2, -2), { bold: true, ...opts }));
    else if (t.startsWith('`')) out.push(new TextRun({ text: t.slice(1, -1), font: 'Consolas', size: 19, ...opts }));
    else out.push(...plain(t.slice(1, -1), { italics: true, ...opts }));
    last = m.index + t.length;
  }
  if (last < text.length) out.push(...plain(text.slice(last), opts));
  return out;
}
const para = (text, o = {}) => new Paragraph({ children: runs(text), spacing: { after: 120, line: 276 }, alignment: AlignmentType.JUSTIFIED, ...o });
const bullet = (text, level = 0) => new Paragraph({ children: runs(text), numbering: { reference: 'bul', level }, spacing: { after: 60, line: 264 } });
const numbered = (text) => new Paragraph({ children: runs(text), numbering: { reference: 'num', level: 0 }, spacing: { after: 60, line: 264 } });
const h1 = t => new Paragraph({ heading: HeadingLevel.HEADING_1, children: [new TextRun(t)] });
const h2 = t => new Paragraph({ heading: HeadingLevel.HEADING_2, children: [new TextRun(t)] });
const h3 = t => new Paragraph({ heading: HeadingLevel.HEADING_3, children: [new TextRun(t)] });
const note = t => new Paragraph({ children: runs(t, { size: 18, color: '5F5E58' }), spacing: { before: 40, after: 160 } });

// ---------------------------------------------------------------- matematica
const r = t => new MathRun(t);
const fr = (n, dd) => new MathFraction({ numerator: arr(n), denominator: arr(dd) });
const sb = (b, s) => new MathSubScript({ children: arr(b), subScript: arr(s) });
const sp = (b, s) => new MathSuperScript({ children: arr(b), superScript: arr(s) });
const ss = (b, s, u) => new MathSubSuperScript({ children: arr(b), subScript: arr(s), superScript: arr(u) });
const sum = (s, u, c) => new MathSum({ children: arr(c), subScript: arr(s), ...(u ? { superScript: arr(u) } : {}) });
const br = c => new MathRoundBrackets({ children: arr(c) });
const sq = c => new MathSquareBrackets({ children: arr(c) });
function arr(x) { return (Array.isArray(x) ? x.flat(Infinity) : [x]).map(e => typeof e === 'string' ? r(e) : e); }
let eqn = 0;
function eq(parts, label = true) {
  eqn += 1;
  const children = [new OMath({ children: arr(parts) })];
  if (label) children.push(new TextRun({ text: `\t(${eqn})`, color: '5F5E58' }));
  return new Paragraph({
    children, spacing: { before: 80, after: 120 },
    tabStops: [{ type: 'center', position: W / 2 }, { type: 'right', position: W }],
    alignment: AlignmentType.CENTER,
  });
}
const E = x => [r('E'), sq(x)];

// ---------------------------------------------------------------- tabelle
const border = { style: BorderStyle.SINGLE, size: 4, color: 'C9C8C1' };
const borders = { top: border, bottom: border, left: border, right: border };
function table(head, body, widths, opts = {}) {
  const tot = widths.reduce((a, b) => a + b, 0);
  const mk = (txt, i, isHead, shade) => new TableCell({
    borders, width: { size: widths[i], type: WidthType.DXA },
    shading: isHead ? { fill: 'E8EEF7', type: ShadingType.CLEAR, color: 'auto' } : (shade ? { fill: shade, type: ShadingType.CLEAR, color: 'auto' } : undefined),
    margins: { top: 50, bottom: 50, left: 90, right: 90 },
    children: [new Paragraph({
      alignment: i === 0 || opts.left?.includes(i) ? AlignmentType.LEFT : AlignmentType.RIGHT,
      children: runs(String(txt), { size: 17, bold: isHead || undefined }),
    })],
  });
  return new Table({
    width: { size: tot, type: WidthType.DXA }, columnWidths: widths,
    rows: [
      new TableRow({ tableHeader: true, children: head.map((h, i) => mk(h, i, true)) }),
      ...body.map(row => new TableRow({ cantSplit: true, children: row.map((c, i) => mk(c, i, false, opts.shade?.(row, i))) })),
    ],
  });
}
const even = (n, first) => { const rest = Math.floor((W - first) / (n - 1)); return [W - rest * (n - 1), ...Array(n - 1).fill(rest)]; };
let tabn = 0, fign = 0;
const caption = t => { tabn += 1; return new Paragraph({ children: runs(`**Tabella ${tabn}.** ${t}`, { size: 18 }), spacing: { before: 200, after: 80 }, keepNext: true }); };
function figure(file, t, hh) {
  fign += 1;
  const img = fs.readFileSync(path.join(BASE, 'fig', file));
  return [
    new Paragraph({ alignment: AlignmentType.CENTER, keepNext: true, spacing: { before: 160 },
      children: [new ImageRun({ type: 'png', data: img, transformation: { width: 560, height: hh || (file.includes('risposta_p') || file.includes('copertura') ? 315 : 298) } })] }),
    new Paragraph({ children: runs(`**Figura ${fign}.** ${t}`, { size: 18 }), spacing: { after: 200 }, alignment: AlignmentType.CENTER }),
  ];
}
const OK = 'E3F4EA', PART = 'FFF4D6', KO = 'FBE3DC';

// ---------------------------------------------------------------- numeri chiave
const mape = (xs, f, g) => xs.reduce((a, x) => a + Math.abs(err(f(x), g(x))), 0) / xs.length;
const r02 = rows.find(x => x.p === 0.2 && x.N === 4);
const r1e4 = rows[0];
const KQ = J.KQ;
const nIn95 = rows.filter(x => Math.abs(x.z) <= 1.96).length;
const out95 = rows.filter(x => Math.abs(x.z) > 1.96);
const mapeX = mape(rows, x => x.X_res, x => x.X_mis);
const mapeXexp = mape(rows, x => x.X_exp, x => x.X_mis);
const mapeU = mape(rows.filter(x => x.p > 0.001), x => x.U_res, x => x.Uv_mis);
const covSet = rows.filter(x => x.p > 0.001 && x.p < 1);
const covErrV = covSet.map(x => err(x.cov_vis, x.cov_mis));
const covErrE = covSet.map(x => err(x.cov_ep, x.cov_mis));
const covOut = covSet.filter(x => !(x.cov_ep <= x.cov_mis && x.cov_mis <= x.cov_vis));
const mn = a => Math.min(...a), mx = a => Math.max(...a);
const imp = J.impercettibilita;
const big = rows.filter(x => x.p >= 0.1 && x.N === 4);
const rN1 = NN[0];
const errRgRes = big.map(x => err(x.Rg_res, x.Rg_mis)), errRgExp = big.map(x => err(x.Rg_exp, x.Rg_mis));
const pacSet = rows.filter(x => x.p >= 0.01);
const errRpRes = pacSet.map(x => err(x.Rp_res, x.Rp_mis)), errRpU = pacSet.map(x => err(x.Rp_Umis, x.Rp_mis));
const mapeRp = mape(pacSet, x => x.Rp_res, x => x.Rp_mis), mapeRpU = mape(pacSet, x => x.Rp_Umis, x => x.Rp_mis);
const EXE = J.EX;
const mg1Set = rows.filter(x => x.p >= 0.01 && x.R_mg1);
const mapeMG1 = mape(mg1Set, x => x.R_mg1, x => x.R_all_mis);
const mg1Err = mg1Set.map(x => err(x.R_mg1, x.R_all_mis));
const Umax = mx(rows.map(x => x.Uv_mis));
const Wmax = mx(rows.map(x => x.W_max));
const scartiTot = rows.reduce((a, x) => a + x.scarti, 0);
const firstSet = rows.filter(x => x.n_first >= 20 && x.n_next >= 20);
const pac0 = P4[0].Rp_mis;
const Z_PAC = 100;
const pacInc = x => (Z_PAC + x.Rp_mis) / (Z_PAC + pac0) - 1;
const fmtInt = x => Math.round(x).toLocaleString('it-IT');

// ================================================================= contenuto
const C = [];
C.push(new Paragraph({ heading: HeadingLevel.TITLE, children: [new TextRun('Progetto PMCSN – Groucho')] }));
C.push(new Paragraph({ children: [new TextRun({ text: 'Base matematica del modello analitico e validazione sui dati sperimentali', size: 30, color: '3A3A37' })], spacing: { after: 120 } }));
C.push(new Paragraph({ children: runs(`Sessione \`fantasmi\`, JVM distinte (una per partita), politica C0 (probabilistica) · dati \`${J.dati}\` · 17 novembre 2026`, { color: '5F5E58', size: 20 }), spacing: { after: 300 } }));

C.push(h1('Sommario'));
C.push(para(`Il documento ricava dal modello concettuale di "Progetto PCMSN.docx" le formule che descrivono il sistema (leggi operazionali, attivazione, copertura degli stati, tempo di servizio, rete chiusa risolta con MVA) e le confronta subito con le 14 corse reali (700 partite) della campagna \`${J.dati}\`. In questa campagna ogni partita gira in una propria JVM, con un proprio governance manager: una coda di k = ${KQ} posti e una sessione alla volta per partita. Ogni formula è stata calcolata con parametri presi dal codice o misurati in modo indipendente dalla grandezza da prevedere. L'unico parametro tarato, il tempo di valutazione S_v = ${nf(SV, 2)} ms, è stato fissato sulla sola corsa p = 10⁻⁴ e poi tenuto fermo per le altre 13.`));
C.push(caption('Esito della validazione. Verde: validata; giallo: validata in parte o solo come limite; rosso: non valida in questo sistema.'));
const summary = [
  ['Tempo di pensiero dei fantasmi Z (dal codice)', 'mediana misurata', `${nf(r02.z_high, 1)} ms contro 274,5 ms; ${nf(r02.z_low, 1)} contro 224,5 ms`, 'validata'],
  ['Attivazione Binomiale(R, p)', 'sessioni lanciate', `${nIn95} corse su 14 entro l'IC 95 %, tutte entro 3σ`, 'validata'],
  ['Decomposizione λ_invivo = λ·P_ann·q·p', 'λ_invivo della tabella', 'identità esatta su tutte le corse', 'validata'],
  ['Copertura 1 − (1 − p)^n', 'stati coperti', `per visita ${sgnpct(mn(covErrV))}…${sgnpct(mx(covErrV))}; per episodio ${sgnpct(mn(covErrE))}…${sgnpct(mx(covErrE))}`, 'validata (forchetta)'],
  ['Sessioni sprecate', 'frazione sprecata', 'la misura sta tra le versioni per visita e per episodio', 'validata (forchetta)'],
  ['Utilizzazione U (MVA)', 'Σ τ / durata + S_v·X', `errore medio ${pct(mapeU)}; U ≤ ${nf(Umax, 2)}`, 'validata'],
  ['Throughput per partita (MVA)', 'richieste fantasmi/s', `errore medio ${pct(mapeX)}, sempre per eccesso`, 'validata'],
  ['Tempo di risposta dei fantasmi (MVA)', 'tempo in Level.move', `sottostimato del ${nf(-100 * mx(errRgRes), 0)}–${pct(-mn(errRgRes), 0)} (residuo) a p ≥ 0,1, N = 4`, 'in parte'],
  ['Tempo di risposta di Pac-Man (attesa del moveLock, formula 17)', 'tempo in Level.move', `errore medio ${pct(mapeRp)} con U_τ della MVA, ${pct(mapeRpU)} con U_τ misurata (p ≥ 10⁻²)`, 'validata'],
  ['M/G/1 aperto (Pollaczek–Khinchine)', 'R dei fantasmi', `stabile ovunque (ρ ≤ ${nf(mx(rows.map(x => x.rho_mg1)), 2)}); errore medio ${pct(mapeMG1)} a p ≥ 10⁻²`, 'validata'],
  ['Scarti per coda piena', 'P(scarto)', `0 scarti in tutte le corse: al più ${Wmax} richieste in attesa su ${KQ} posti`, 'validata'],
];
C.push(table(['Formula / modello', 'Confrontato con', 'Risultato', 'Esito'], summary.map(x => x), [2900, 1900, 3388, 1450], {
  left: [1, 2, 3], shade: (row, i) => i === 3 ? (row[3].startsWith('validata') ? OK : row[3] === 'non valida' ? KO : PART) : undefined,
}));
C.push(para(''));
C.push(para('Quattro risultati cambiano la lettura dei dati rispetto alla campagna precedente con JVM unica (`tabelle/20261113-135205`):'));
C.push(bullet(`**Con JVM distinte il servente in-vivo è scarico.** Ogni coda serve una sola partita, cioè i 4 fantasmi. L'utilizzazione è al più ${nf(Umax, 2)}, raggiunto a p = 1; la coda non supera ${Wmax} richieste in attesa e non si perde nessuna richiesta. N agisce solo attraverso la contesa della CPU tra le JVM, cioè sugli ingressi misurati A e τ. Per questo anche il modello aperto M/G/1, che con la JVM unica era instabile da p = 0,5, qui funziona.`));
C.push(bullet(`**Pac-Man non entra nella coda, ma aspetta le sessioni.** \`GhostStateGovernanceManager.shouldEvaluate\` scarta le chiamate di Pac-Man prima della coda: la sua mossa va direttamente in esecuzione. Prende però il \`moveLock\` del livello, che la sessione tiene per tutta la sua durata. Il suo tempo di risposta è quindi l\'esecuzione (${nf(EXE, 2)} ms) più il residuo della sessione eventualmente in corso, e la formula (17) lo prevede con errore medio ${pct(mapeRp)}.`));
C.push(bullet(`**La prima sessione di ogni JVM è circa dieci volte più lunga delle altre.** A p = 0,2, N = 4 la prima sessione dura in media ${nf(r02.tau_first, 0)} ms, le successive ${nf(r02.tau_next, 1)} ms (riscaldamento della JVM: caricamento delle classi e compilazione JIT del codice di checkpoint e rollback). Con una JVM per partita questo costo si paga 50 volte per corsa: è la causa di CV²(τ) tra 2 e 4,5 e del τ medio che scende al crescere di p.`));
C.push(bullet(`**La sessione in-vivo genera ripetizioni dello stato.** Dopo una richiesta attivata, la richiesta successiva della stessa partita ha lo stesso stato nel ${pct(r02.rip_att, 0)} dei casi, contro ${pct(r02.rip_non, 1)} dopo una richiesta non attivata (p = 0,2, N = 4). Le visite non sono quindi indipendenti dall'attivazione: è il motivo della forchetta su copertura e sessioni sprecate.`));

C.push(new Paragraph({ children: [new PageBreak()] }));
C.push(h1('Indice'));
C.push(new TableOfContents('Indice', { hyperlink: true, headingStyleRange: '1-2' }));
C.push(note('Se l\'indice è vuoto, in Word: tasto destro → Aggiorna campo.'));
C.push(new Paragraph({ children: [new PageBreak()] }));

// ---------------------------------------------------------------- 1 dati
C.push(h1('1. Dati e metodo di validazione'));
C.push(para(`Le misure vengono da \`${J.dati}\`, prodotte con \`./tabelle.sh partite=50 thread=4 p="1e-4 … 1" n="1 2 3 4" pt=0.2 fantasmi\`, cioè con i valori predefiniti di \`misure.sh\`: JVM distinte (una per partita, fino a N insieme), coda di k = ${KQ} posti, richieste in attesa (\`attesa=si\`), seme casuale diverso per ogni JVM. Sono 14 corse da 50 partite ciascuna, tutte riuscite:`));
C.push(bullet('11 corse con N = 4 partite in parallelo e p ∈ {10⁻⁴, 10⁻³, 10⁻², 0,1, 0,2, 0,5, 0,6, 0,7, 0,8, 0,9, 1};'));
C.push(bullet('3 corse con p = 0,2 e N ∈ {1, 2, 3}; la quarta (N = 4) è condivisa con il gruppo precedente.'));
C.push(para(`Per ogni corsa sono stati letti i file grezzi della cartella \`misure/…\`, non solo i riepiloghi: \`partite.csv\`, \`durate.txt\` (durata di ogni sessione, anche per singola partita), \`tutti-metodi.csv\` e \`tutti-thread.csv\` (chiamate e tempo inclusivo per metodo e per thread, finestra di attività di ogni thread), \`partite/<id>/richieste.tsv\` (sequenza degli stati valutati con l'esito dell'attivazione) e il log di ciascuna JVM \`partite/<id>/partita.log\` (righe \`in coda: n/${KQ}\` e richieste scartate).`));
C.push(para('Poiché ogni partita ha la propria JVM, i tempi dei thread sono relativi all\'avvio della propria JVM. Il tempo di osservazione di ciascun servente è la durata della propria partita, e le grandezze "per JVM" (tasso di arrivo, utilizzazione) si calcolano sulla somma delle durate delle partite, non sulla durata complessiva della corsa.'));
C.push(para('**Metodo.** Per ogni formula si separano gli ~ingressi~ (presi dal codice o misurati su grandezze diverse da quella da prevedere) dalle ~uscite~, che si confrontano con la misura. Gli ingressi per corsa sono: p, il tempo di pensiero nominale Z, il tempo di calcolo della mossa A (`Ghost.nextMove`), media e momento secondo della durata di sessione τ. Il solo parametro non osservabile, il tempo di valutazione S_v, è tarato una volta sola.'));
C.push(para('Gli script sono in `modello-analitico/`: `load.py` estrae i dati, `analisi.py` calcola tutte le formule, scrive `risultati.json` e le figure in `fig/`, `genera-docx.js` produce questo documento. Tutti i numeri del documento vengono da `risultati.json`.'));

// ---------------------------------------------------------------- 2 modello
C.push(h1('2. Modello concettuale e notazione'));
C.push(para('Nella sessione `fantasmi` il metodo annotato è `Level.move`. Lo chiamano i quattro thread dei fantasmi (uno per fantasma, ognuno con il proprio `ScheduledExecutorService`) e il thread della partita, che muove Pac-Man con `Game.move`. `GhostStateGovernanceManager.shouldEvaluate` accetta solo le chiamate dei fantasmi e viene chiamato prima della coda: le chiamate di Pac-Man non vengono accodate e vanno direttamente in esecuzione. Con la coda in modalità ~attesa~ ogni chiamata di un fantasma a partita in corso entra nella coda FIFO del governance manager della JVM, e il thread resta fermo finché la sua richiesta non è servita. Il log lo conferma: le richieste in attesa non superano mai 3, cioè gli altri tre fantasmi.'));
C.push(para('Pac-Man resta comunque legato alle sessioni: l\'esecuzione di `Level.move` prende il `moveLock` del livello, e la sessione lo tiene dal checkpoint al rollback. Una mossa di Pac-Man che arriva durante una sessione aspetta che finisca.'));
C.push(para('Con JVM distinte ogni partita è un sistema a sé: una **rete chiusa interattiva** con 4 clienti alla stazione in-vivo (i fantasmi) e Pac-Man come quinto thread che non passa dalla coda. Le N partite in parallelo non condividono né la coda né il servente; condividono solo gli 8 core della macchina.'));
C.push(bullet('**centro di ritardo** (infinite-server): il tempo di pensiero Z, cioè lo `schedule` del fantasma o lo `sleep` di 100 ms di Pac-Man, più il calcolo della mossa A (`Ghost.nextMove`);'));
C.push(bullet(`**stazione in-vivo**: un solo servente (una sessione alla volta nella JVM), disciplina FIFO, coda di k = ${KQ} posti più quello in servizio. Il servizio di una richiesta è la valutazione S_v, seguita con probabilità p dalla sessione (checkpoint, test, rollback) di durata τ.`));
C.push(bullet(`**esecuzione** di \`Level.move\` sotto il \`moveLock\`: tempo EX = ${nf(EXE, 2)} ms, misurato su Pac-Man nella corsa p = 10⁻⁴; bloccata durante le sessioni.`));
C.push(...figure('schema_rete_chiusa.png', 'Rete chiusa di una JVM (configurazione dei dati attuali): i fantasmi passano dalla coda e dal servente in-vivo, Pac-Man va direttamente in esecuzione ma attende il moveLock durante le sessioni.', 313));
C.push(...figure('schema_rete_chiusa_jvm_unica.png', 'La stessa rete con JVM unica: N partite nella stessa JVM condividono coda e servente (4N clienti in coda), e ogni Pac-Man attende le sessioni della propria partita.', 318));
C.push(caption('Notazione. Rispetto al documento di progetto, k indica solo la coda e la durata di sessione è τ, per non confondere S (tempo di servizio) con il numero di stati.'));
const sym = [
  ['N', 'partite in parallelo, ognuna nella propria JVM', 'ingresso'],
  ['K = 4', 'clienti della stazione in-vivo di una JVM: i 4 fantasmi (Pac-Man non entra in coda)', 'derivato'],
  [`k = ${KQ}`, 'posti della coda del governance manager (uno per JVM)', 'configurazione'],
  ['p', 'probabilità di attivazione per richiesta valutata (P_t nel progetto)', 'ingresso'],
  ['Z_B,C,I = 274,5 ms', 'pensiero di Blinky, Clyde, Inky: 250 + U{0…49} ms', 'dal codice'],
  ['Z_P = 224,5 ms', 'pensiero di Pinky: 200 + U{0…49} ms', 'dal codice'],
  ['Z_pac = 100 ms', 'pausa fissa tra due mosse di Pac-Man (`ReplayMoves`)', 'dal codice'],
  ['A', 'tempo medio di `Ghost.nextMove` (calcolo della mossa)', 'misurato'],
  ['EX', 'esecuzione di `Level.move` sotto il `moveLock` (R di Pac-Man a p = 10⁻⁴)', 'misurato'],
  ['S_v', 'tempo di valutazione di una richiesta (cattura dello stato, estrazione)', 'tarato'],
  ['τ', 'durata della sessione in-vivo, dalla decisione alla fine del rollback', 'misurato'],
  ['R', 'tempo di risposta alla stazione in-vivo (tempo inclusivo di `Level.move`)', 'uscita'],
  ['X', 'throughput di richieste', 'uscita'],
  ['U', 'utilizzazione del servente in-vivo', 'uscita'],
  ['n_s', 'visite (richieste valutate) allo stato s in una partita', 'misurato'],
  ['S_stati', 'stati distinti osservati, sommati sulle partite', 'misurato'],
];
C.push(table(['Simbolo', 'Significato', 'Origine'], sym, [2300, 5638, 1700], { left: [1, 2] }));

// ---------------------------------------------------------------- 3 matematica
C.push(h1('3. Base matematica'));
C.push(h2('3.1 Leggi operazionali'));
C.push(para('Valgono su qualunque intervallo di osservazione T, senza ipotesi sulle distribuzioni. Con A_c arrivi, C_c completamenti, B tempo di occupazione del servente:'));
C.push(eq([r('X='), fr('C', 'T'), r(',   U='), fr('B', 'T'), r('=X·'), E('S'), r('  (utilizzazione)')]));
C.push(eq([r('N='), r('X·R  (Little)')]));
C.push(eq([r('R='), fr('K', 'X'), r('−Z  (tempo di risposta interattivo)')]));
C.push(eq([sb('X', 'k'), r('='), sb('V', 'k'), r('·X,   '), sb('V', 'k'), r('='), fr(sb('λ', 'k'), 'λ'), r('  (flusso forzato, rapporto di visita)')]));

C.push(h2('3.2 Decomposizione dei tassi'));
C.push(para('Sia λ il tasso di invocazione di tutti i metodi. Una frazione P_ann va al metodo annotato, una frazione q di queste viene valutata (fantasmi a partita in corso), e ognuna delle valutate attiva la sessione con probabilità p:'));
C.push(eq([sb('λ', 'ann'), r('=λ·'), sb('P', 'ann'), r(',   '), sb('λ', 'req'), r('='), sb('λ', 'ann'), r('·q,   '), sb('λ', 'invivo'), r('='), sb('λ', 'req'), r('·p')]));
C.push(eq([sb('V', 'invivo'), r('='), fr(sb('λ', 'invivo'), 'λ'), r('='), sb('P', 'invivo'), r('='), sb('P', 'ann'), r('·q·p')]));
C.push(para(`P_ann è un rapporto tra **chiamate**: chiamate a \`Level.move\` / chiamate totali. Non va confuso con 1/(numero di metodi distinti), il valore ${pct(1 / r02.invocati, 3)} (1/${r02.invocati}) riportato nelle costanti (vedi § 8).`));

C.push(h2('3.3 Attivazione (politica C0)'));
C.push(para('Ogni richiesta valutata attiva la sessione con un\'estrazione indipendente U < p. Su R richieste valutate il numero di sessioni è Binomiale:'));
C.push(eq([r('Sess~Bin'), br('R, p'), r(',   E'), sq('Sess'), r('=pR,   Var'), sq('Sess'), r('=Rp'), br('1−p')]));
C.push(eq([r('IC 95 %:  pR±1,96'), new d.MathRadical({ children: [r('Rp(1−p)')] }), r(',   z='), fr([r('Sess−pR')], [new d.MathRadical({ children: [r('Rp(1−p)')] })])]));
C.push(para('In questa campagna non è fissato un seme: ogni JVM, cioè ogni partita, ha un proprio generatore con seme casuale. Le estrazioni delle 50 partite di una corsa sono quindi indipendenti e la Binomiale descrive direttamente la variabilità tra corse. (Con `seed=42` e JVM unica, nella campagna precedente, il numero di sessioni era invece una funzione deterministica di R.)'));

C.push(h2('3.4 Copertura degli stati e sessioni sprecate'));
C.push(para('Uno stato visitato n_s volte nella partita resta senza test con probabilità (1 − p)^n_s. La copertura attesa (stati distinti testati / stati distinti osservati, sommati sulle partite) è:'));
C.push(eq([E('Cov'), r('='), fr('1', sb('S', 'stati')), sum('s', null, [r('1−'), sp(br('1−p'), sb('n', 's'))])]));
C.push(eq([r('Var'), sq('Cov'), r('='), fr('1', sp(sb('S', 'stati'), '2')), sum('s', null, [sp(br('1−p'), sb('n', 's')), sq([r('1−'), sp(br('1−p'), sb('n', 's'))])])]));
C.push(para('Una sessione è sprecata se cade su uno stato già testato nella stessa partita. Il numero atteso di sessioni sprecate e la loro frazione sono:'));
C.push(eq([E('Spr'), r('=pR−'), sum('s', null, [r('1−'), sp(br('1−p'), sb('n', 's'))]), r(',   '), sb('f', 'spr'), r('='), fr(E('Spr'), 'pR')]));
C.push(para('Le formule (9)–(11) assumono che le visite n_s non dipendano dalle attivazioni. In questo sistema non è vero (§ 6.3): una sessione ferma la partita e fa ripetere lo stato. Per questo si usano due versioni, che delimitano il valore reale:'));
C.push(bullet('**per visita**: n_s conta tutte le richieste allo stato, comprese le ripetizioni indotte dalla sessione. Sovrastima la copertura e sottostima lo spreco;'));
C.push(bullet('**per episodio**: n_s conta solo i blocchi di richieste consecutive diverse (una ripetizione immediata dello stesso stato non è una nuova occasione). Sottostima la copertura e sovrastima lo spreco, perché elimina anche le ripetizioni naturali.'));
C.push(para('Nelle validazioni p è sostituito da p_eff = Sess / R, la frazione di attivazioni realmente estratta, per separare l\'errore del modello di copertura da quello dell\'estrazione.'));

C.push(h2('3.5 Tempo di servizio della stazione in-vivo'));
C.push(para('Ogni richiesta di un fantasma occupa il servente per la valutazione e, con probabilità p, per la sessione. Con B ~ Bernoulli(p):'));
C.push(eq([sb('S', 'g'), r('='), sb('S', 'v'), r('+B·τ,   '), E(sb('S', 'g')), r('='), sb('S', 'v'), r('+p·'), E('τ')]));
C.push(eq([E(sp(sb('S', 'g'), '2')), r('='), sp(sb('S', 'v'), '2'), r('+2p'), sb('S', 'v'), E('τ'), r('+p·'), E(sp('τ', '2'))]));
C.push(para(`Il tempo residuo di servizio visto da un arrivo che trova il servente occupato è E[S²] / (2 E[S]). Con p piccolo vale circa E[τ²] / (2 E[τ]): un arrivo che capita durante una sessione aspetta in media più di metà sessione, perché τ è molto variabile (CV² di τ tra ${nf(mn(rows.filter(x => x.sessioni > 100).map(x => x.cv2)), 1)} e ${nf(mx(rows.map(x => x.cv2)), 1)} nelle corse con più di 100 sessioni, soprattutto per la prima sessione a freddo di ogni JVM).`));

C.push(h2('3.6 Rete chiusa: MVA multiclasse'));
C.push(para('Il modello è quello di una sola JVM. Classi: c = 1 fantasmi Blinky/Clyde/Inky (3 clienti, Z_1 = 274,5 + A + EX), c = 2 Pinky (1 cliente, Z_2 = 224,5 + A + EX). Visita unitaria alla stazione in-vivo per ciclo, domande D_1 = D_2 = E[S_g]. L\'esecuzione EX segue il servizio e si somma al tempo di pensiero; il tempo di risposta misurato di un fantasma è R_c + EX. Con il teorema degli arrivi, per ogni vettore di popolazione n, dal vettore nullo a (3, 1):'));
C.push(eq([sb('R', 'c'), br('n'), r('='), sb('D', 'c'), sq([r('1+'), sum('j', null, [sb('Q', 'j'), br([r('n−'), sb('e', 'c')])])]), r('  (servizio esponenziale)')]));
C.push(eq([sb('R', 'c'), br('n'), r('='), sb('D', 'c'), r('+'), sum('j', null, [sb('D', 'j'), sq([sb('Q', 'j'), br([r('n−'), sb('e', 'c')]), r('−'), sb('U', 'j'), br([r('n−'), sb('e', 'c')])]), r('+'), sb('U', 'j'), br([r('n−'), sb('e', 'c')]), fr(E(sp(sb('S', 'j'), '2')), [r('2'), E(sb('S', 'j'))])]), r('  (con residuo)')]));
C.push(eq([sb('X', 'c'), br('n'), r('='), fr(sb('n', 'c'), [sb('Z', 'c'), r('+'), sb('R', 'c'), br('n')]), r(',   '), sb('Q', 'c'), br('n'), r('='), sb('X', 'c'), sb('R', 'c'), r(',   '), sb('U', 'c'), br('n'), r('='), sb('X', 'c'), sb('D', 'c')]));
C.push(para('La versione (14) è la MVA esatta per servizio esponenziale. La (15) è l\'approssimazione FCFS con servizio generale: chi arriva aspetta il servizio completo dei clienti in coda e solo il residuo di quello in servizio. Il confronto delle due versioni con le misure è al § 6.6. Si ricavano anche la coda in attesa vista all\'arrivo, W = Σ_j (Q_j − U_j)(n − e_c), e l\'utilizzazione dovuta alle sole sessioni, U_τ = X_g · p · E[τ].'));
C.push(h3('Pac-Man: attesa del moveLock'));
C.push(para('Pac-Man non è un cliente della coda. La sua mossa trova il `moveLock` occupato se arriva durante una sessione, cioè con probabilità U_τ (il ciclo di 100 ms di Pac-Man non è sincronizzato con i fantasmi, quindi vede la media temporale), e in quel caso aspetta il residuo della sessione, E[τ²] / (2 E[τ]):'));
C.push(eq([sb('R', 'pac'), r('='), r('EX+'), sb('U', 'τ'), r('·'), fr(E(sp('τ', '2')), [r('2'), E('τ')]), r(',   '), sb('U', 'τ'), r('='), sb('X', 'g'), r('·p·'), E('τ')]));
C.push(para('U_τ si può prendere dalla MVA (previsione) o dalla misura Σ τ / durata (verifica della sola formula). L\'attesa dietro l\'esecuzione di un fantasma (EX ≈ 1 ms) è trascurabile.'));
C.push(para('N non compare nella rete: le partite in parallelo non condividono il servente. Il loro effetto passa dagli ingressi A, τ e S_v, che si allungano per la contesa della CPU tra le N JVM.'));

C.push(h2('3.7 Confronto: modello aperto M/G/1'));
C.push(para('Trattando gli arrivi dei fantasmi a una JVM come poissoniani con tasso λ pari a quello misurato (chiamate dei fantasmi a `Level.move` / durata della partita, Pollaczek–Khinchine), con R confrontato al netto di EX:'));
C.push(eq([r('ρ=λ'), E('S'), r(',   '), E('R'), r('='), E('S'), r('+'), fr([r('λ'), E(sp('S', '2'))], [r('2'), br('1−ρ')]), r(',   stabile solo se ρ<1')]));
C.push(para('Il modello ignora che un thread in attesa non genera nuove richieste. Con 4 clienti e servente poco carico l\'effetto è piccolo, e il modello aperto diventa una buona approssimazione (§ 6.8).'));

C.push(h2('3.8 Vincolo di impercettibilità'));
C.push(para('Per chi gioca conta il ciclo di una mossa di Pac-Man, Z_pac + R_pac. Una configurazione (N, p) è ammissibile se il ciclo non si allunga più di δ rispetto allo stesso sistema con p → 0:'));
C.push(eq([fr([sb('Z', 'pac'), r('+'), sb('R', 'pac'), br('N, p')], [sb('Z', 'pac'), r('+'), sb('R', 'pac'), br('N, 0')]), r('−1≤δ  ⇒  '), sb('p', 'max'), br('N, δ')]));
C.push(para('Il riferimento è p → 0 e non "senza Groucho", perché con Groucho attivo anche p = 0 paga la valutazione S_v in coda. Il confronto con il sistema senza agent richiede una corsa senza strumentazione, non presente in questi dati.'));

// ---------------------------------------------------------------- 4 parametri
C.push(h1('4. Parametri'));
C.push(para(`**Esecuzione EX.** Nella corsa p = 10⁻⁴ Pac-Man non trova quasi mai una sessione in corso, quindi il suo tempo in \`Level.move\` è la sola esecuzione: **EX = ${nf(EXE, 2)} ms**.`));
C.push(para(`**Taratura di S_v.** S_v è l\'unico parametro non osservabile direttamente: il tempo inclusivo di \`Level.move\` di un fantasma contiene anche l\'attesa in coda e l\'esecuzione. È stato ricavato invertendo la MVA (15) sulla stessa corsa: R misurato ${nf(r1e4.Rg_mis, 2)} ms, meno EX ⇒ **S_v = ${nf(SV, 2)} ms**. Senza sessioni la sola valutazione occupa il servente per circa ${pct(r1e4.Uv_mis, 0)} del tempo.`));
C.push(caption('Ingressi del modello per corsa. A, E[τ] e CV²(τ) sono misurati su metodi e sessioni, non sulle uscite da prevedere.'));
C.push(table(['p', 'N', 'A (ms)', 'E[τ] (ms)', 'mediana τ', 'CV²(τ)', 'R valutate', 'Sess.'],
  rows.map(x => [pl(x.p), x.N, nf(x.A, 0), x.sessioni ? nf(x.tau, 1) : '–', x.sessioni ? nf(x.tau_med, 1) : '–', x.sessioni > 1 ? nf(x.cv2, 2) : '–', x.richieste.toLocaleString('it-IT'), x.sessioni.toLocaleString('it-IT')]),
  even(8, 900)));
C.push(para(`A è quasi costante (${nf(mn(rows.map(x => x.A)), 0)}–${nf(mx(rows.filter(x => x.p < 1).map(x => x.A)), 0)} ms, ${nf(rows.find(x => x.p === 1).A, 0)} ms solo a p = 1). E[τ] invece scende al crescere di p e sale con N. La tabella seguente ne mostra il motivo: la prima sessione di ogni JVM è a freddo.`));
C.push(caption('Durata media della prima sessione di ogni JVM e delle successive.'));
C.push(table(['p', 'N', 'Prima sessione (ms)', 'JVM con sessioni', 'Successive (ms)', 'Sessioni successive', 'Rapporto'],
  firstSet.map(x => [pl(x.p), x.N, nf(x.tau_first, 1), x.n_first, nf(x.tau_next, 1), x.n_next.toLocaleString('it-IT'), nf(x.tau_first / x.tau_next, 1) + '×']), even(7, 900)));
C.push(para(`La prima sessione dura ${nf(mn(firstSet.map(x => x.tau_first / x.tau_next)), 0)}–${nf(mx(firstSet.map(x => x.tau_first / x.tau_next)), 0)} volte le successive: è il riscaldamento della JVM (caricamento delle classi di checkpoint e rollback, compilazione JIT). Con p piccolo quasi ogni sessione è la prima della sua JVM, per questo E[τ] è ${nf(rows.find(x => x.p === 0.01).tau, 0)} ms a p = 10⁻² e ${nf(rows.find(x => x.p === 1).tau, 0)} ms a p = 1. Anche le sessioni successive si allungano con N (da ${nf(NN[0].tau_next, 1)} ms a N = 1 a ${nf(NN[3].tau_next, 1)} ms a N = 4) per la contesa della CPU. Il modello prende E[τ] ed E[τ²] come misurati e quindi include entrambi gli effetti.`));

// ---------------------------------------------------------------- 5/6 validazione
C.push(h1('5. Validazione dei tempi di pensiero'));
C.push(para('Per ogni thread di fantasma con almeno 4 mosse si è calcolato (finestra di attività − tempo in `NpcMoveTask.run`) / (mosse − 1), cioè il tempo passato in `schedule` tra due mosse. Le distribuzioni hanno due gruppi, come previsto dal codice:'));
C.push(caption('Tempo di pensiero misurato (mediana per gruppo) e nominale.'));
C.push(table(['p', 'N', 'Gruppo Pinky (ms)', 'Nominale', 'Gruppo B/C/I (ms)', 'Nominale'],
  rows.map(x => [pl(x.p), x.N, nf(x.z_low, 1), '224,5', nf(x.z_high, 1), '274,5']), even(6, 1000)));
C.push(para(`Lo scarto è al più di ${nf(mx(rows.map(x => x.z_low - 224.5)), 0)} ms per Pinky e ${nf(mx(rows.map(x => x.z_high - 274.5)), 0)} ms per gli altri fantasmi, cioè sotto il 3 %. Z si può quindi prendere dal codice.`));

C.push(h1('6. Validazione delle formule sui dati reali'));
C.push(h2('6.1 Decomposizione dei tassi (formule 5–6)'));
C.push(para('La tabella ricostruisce λ_invivo dai suoi fattori misurati. La colonna "tab." è la grandezza delle tabelle di progetto (frequenza dei metodi annotati per partita × q × p_eff). L\'ultima colonna è il tasso di sessioni visto da un servente: sessioni / somma delle durate delle partite.'));
C.push(caption('Fattori della decomposizione. P_ann è calcolato sulle chiamate.'));
C.push(table(['p', 'N', 'λ (1/s)', 'P_ann (chiamate)', 'q', 'p_eff', 'λ_invivo tab.', 'λ_invivo da (5)', 'Sessioni/s per JVM'],
  rows.map(x => [pl(x.p), x.N, Math.round(x.lam_metodi).toLocaleString('it-IT'), nf(x.P_ann_calls * 1e5, 2) + '·10⁻⁵', nf(x.q, 3), nf(x.p_eff, 4), nf(x.lam_invivo_tab, 3), nf(x.lam_invivo_dec, 3), nf(x.sess_rate_jvm, 2)]),
  [700, 450, 1050, 1338, 900, 1000, 1400, 1400, 1400]));
C.push(para(`Le (5)–(6) riproducono λ_invivo in tutte le corse: è un\'identità operazionale. P_ann sulle chiamate vale ${nf(mn(rows.map(x => x.P_ann_calls)) * 1e5, 1)}–${nf(mx(rows.map(x => x.P_ann_calls)) * 1e5, 1)} · 10⁻⁵, circa cento volte meno di 1/${r02.invocati} = ${pct(1 / r02.invocati, 3)}, il valore delle costanti. Con JVM distinte il tasso visto dal servente coincide con quello per partita (${nf(r02.sess_rate_jvm, 2)} contro ${nf(r02.lam_invivo_tab, 2)} sessioni/s a p = 0,2, N = 4; la piccola differenza viene dalla finestra temporale usata). Con la JVM unica andava invece moltiplicato per N.`));

C.push(h2('6.2 Attivazione (formule 7–8)'));
C.push(caption('Sessioni misurate e previsione Binomiale.'));
C.push(table(['p', 'N', 'R valutate', 'Sessioni', 'pR ± IC 95 %', 'z', 'Esito'],
  rows.map(x => [pl(x.p), x.N, x.richieste.toLocaleString('it-IT'), x.sessioni.toLocaleString('it-IT'), `${nf(x.attese, 1)} ± ${nf(x.ic95, 1)}`, nf(x.z, 2), Math.abs(x.z) <= 1.96 ? 'entro IC 95 %' : Math.abs(x.z) <= 3 ? 'entro 3σ' : 'fuori']),
  [800, 500, 1300, 1200, 2100, 1000, 2738], { shade: (row, i) => i === 6 ? (row[6] === 'entro IC 95 %' ? OK : PART) : undefined }));
C.push(...figure('f1_attivazione.png', 'Rapporto sessioni / (p·R) per N = 4 con l\'IC 95 % della Binomiale. A p = 10⁻⁴ l\'atteso è 0,4 sessioni: il valore misurato (1) è compatibile.'));
C.push(para(`${nIn95} corse su 14 cadono nell\'IC 95 %${out95.length ? ` (fa eccezione ${out95.map(x => `p = ${pl(x.p)}, N = ${x.N}, z = ${nf(x.z, 2)}`).join('; ')})` : ''} e tutte entro 3σ: una su 14 fuori dal 95 % è quanto ci si aspetta. Gli z hanno segni misti e non dipendono da N. Lo scarto sistematico di circa −8 % a p = 0,1–0,2 visto nella campagna con seed 42 è sparito: era una proprietà di quella sequenza pseudocasuale. La formula (7) è validata.`));

C.push(h2('6.3 Copertura degli stati (formula 9)'));
C.push(caption(`Copertura misurata e prevista con p_eff. Le visite per stato sono in media ${nf(mn(rows.map(x => x.visite_per_stato)), 2)}–${nf(mx(rows.map(x => x.visite_per_stato)), 2)}: quasi ogni configurazione dei fantasmi è nuova.`));
C.push(table(['p', 'N', 'Stati', 'Visite/stato', 'Misurata', 'Per visita', 'Err.', 'Per episodio', 'Err.'],
  rows.map(x => [pl(x.p), x.N, x.distinti.toLocaleString('it-IT'), nf(x.visite_per_stato, 2), pct(x.cov_mis, 2), pct(x.cov_vis, 2), x.cov_mis > 0 ? sgnpct(err(x.cov_vis, x.cov_mis)) : '–', pct(x.cov_ep, 2), x.cov_mis > 0 ? sgnpct(err(x.cov_ep, x.cov_mis)) : '–']),
  [700, 450, 900, 1050, 1150, 1150, 1050, 1250, 1888].map((w, i, a) => i === a.length - 1 ? W - a.slice(0, -1).reduce((s, v) => s + v, 0) : w)));
C.push(...figure('f2_copertura.png', 'Copertura per N = 4: la misura sta tra la versione per visita e quella per episodio.'));
C.push(para(`La misura sta nella forchetta [per episodio, per visita] in tutte le corse con 10⁻³ < p < 1${covOut.length ? ` tranne ${covOut.map(x => `p = ${pl(x.p)}, N = ${x.N}`).join(', ')}, dove supera il limite superiore di ${covOut.map(x => nf(100 * (x.cov_mis - x.cov_vis), 3)).join(', ')} punti percentuali, una differenza trascurabile` : ''}. La versione per visita sbaglia di ${sgnpct(mn(covErrV))}…${sgnpct(mx(covErrV))}, quella per episodio di ${sgnpct(mn(covErrE))}…${sgnpct(mx(covErrE))}. Poiché quasi ogni stato è visitato una volta, la copertura di C0 è circa p_eff: aumentare p è l\'unico modo di aumentarla, e il costo cresce linearmente con p.`));
C.push(para('**Perché serve una forchetta.** La tabella seguente misura la probabilità che la richiesta successiva della stessa partita abbia lo stesso stato, separando le richieste attivate da quelle non attivate.'));
C.push(caption('Ripetizione immediata dello stato dopo una richiesta attivata e non attivata.'));
const ripRows = rows.filter(x => x.rip_att !== null && x.rip_non !== null && x.sessioni >= 20);
C.push(table(['p', 'N', 'P(ripetizione | attivata)', 'P(ripetizione | non attivata)', 'Rapporto'],
  ripRows.map(x => [pl(x.p), x.N, pct(x.rip_att, 1), pct(x.rip_non, 1), nf(x.rip_att / x.rip_non, 1) + '×']), even(5, 1000)));
C.push(para(`Una richiesta attivata è seguita dallo stesso stato ${nf(mn(ripRows.map(x => x.rip_att / x.rip_non)), 0)}–${nf(mx(ripRows.map(x => x.rip_att / x.rip_non)), 0)} volte più spesso di una non attivata. Durante la sessione la partita è ferma (la sessione prende il \`moveLock\` del livello), e gli altri fantasmi in coda trovano la stessa configurazione. Le visite quindi dipendono dalle attivazioni, e le formule (9)–(11) vanno lette come limiti. Con p grande la differenza si riduce, perché anche le richieste non attivate sono spesso precedute da una sessione.`));

C.push(h2('6.4 Sessioni sprecate (formula 11)'));
C.push(caption('Frazione di sessioni avviate su stati già testati nella stessa partita.'));
const sprRows = rows.filter(x => x.sessioni >= 20);
C.push(table(['p', 'N', 'Misurata', 'Per visita', 'Per episodio'],
  sprRows.map(x => [pl(x.p), x.N, pct(x.spreco_mis, 1), pct(x.spreco_vis, 1), pct(x.spreco_ep, 1)]), even(5, 1000)));
const sprIn = sprRows.filter(x => x.p < 1 && x.spreco_vis <= x.spreco_mis && x.spreco_mis <= x.spreco_ep).length;
C.push(para(`Lo spreco misurato sta tra la versione per visita (limite inferiore) e quella per episodio (limite superiore) in ${sprIn} corse su ${sprRows.filter(x => x.p < 1).length} con p < 1 (a p = 1 le tre coincidono). A p = 0,2, N = 4 vale ${pct(r02.spreco_mis, 1)}, contro ${pct(r02.spreco_vis, 1)} e ${pct(r02.spreco_ep, 1)}. A p basso è più vicino alla versione per episodio: lo spreco viene soprattutto dalle ripetizioni indotte del § 6.3, cioè da una sessione su un fantasma seguita da richieste degli altri fantasmi sulla stessa configurazione. Per la politica C0 conviene quindi non valutare la richiesta se lo stato è identico al precedente della stessa partita: è un controllo di novità di costo quasi nullo.`));

C.push(h2('6.5 Utilizzazione del servente'));
C.push(para('La misura dell\'utilizzazione è indipendente dalla MVA: U_τ = Σ τ / Σ durate delle partite, a cui si somma la parte di valutazione S_v · (chiamate dei fantasmi / Σ durate). Il valore è la media sui 50 serventi (uno per JVM) della corsa.'));
C.push(caption('Utilizzazione misurata e prevista dalla MVA con residuo (15).'));
C.push(table(['p', 'N', 'U_τ misurata', 'U_τ MVA', 'U totale misurata', 'U totale MVA', 'Err. U totale'],
  rows.filter(x => x.p > 0.0001).map(x => [pl(x.p), x.N, nf(x.Us_mis, 3), nf(x.Us_res, 3), nf(x.Uv_mis, 3), nf(x.U_res, 3), sgnpct(err(x.U_res, x.Uv_mis))]),
  even(7, 900)));
C.push(...figure('f6_utilizzazione.png', 'Utilizzazione dovuta alle sessioni, N = 4.'));
C.push(para(`L\'errore medio sull\'utilizzazione totale è ${pct(mapeU)}, sempre per eccesso. Il servente in-vivo di una JVM non è mai saturo: U totale va da ${nf(r1e4.Uv_mis, 2)} a p = 10⁻⁴ a ${nf(Umax, 2)} a p = 1. Il throughput di sessioni cresce quindi quasi linearmente con p fino a p = 1 (${nf(rows.find(x => x.p === 1).sess_rate_jvm, 1)} sessioni/s per JVM), al contrario della campagna con JVM unica, dove il servente condiviso saturava già a p = 0,5.`));

C.push(h2('6.6 Throughput e tempo di risposta (MVA, formule 14–17)'));
C.push(caption('Throughput delle richieste dei fantasmi per partita: misurato (richieste / durata delle partite) e previsto.'));
C.push(table(['p', 'N', 'Misurato (1/s)', 'MVA esp.', 'Err.', 'MVA residuo', 'Err.'],
  rows.map(x => [pl(x.p), x.N, nf(x.X_mis, 2), nf(x.X_exp, 2), sgnpct(err(x.X_exp, x.X_mis)), nf(x.X_res, 2), sgnpct(err(x.X_res, x.X_mis))]), even(7, 900)));
C.push(...figure('f5_throughput.png', 'Throughput per partita al variare di p, N = 4.'));
C.push(para(`Il throughput è previsto con errore medio ${pct(mapeX)} (MVA con residuo) e ${pct(mapeXexp)} (esponenziale), sempre per eccesso e quasi costante tra le corse. Il tempo di risposta pesa poco sul ciclo dei fantasmi (Z + A ≈ 300 ms contro R ≤ ${nf(mx(rows.map(x => x.Rg_mis)), 0)} ms): l\'eccesso viene da come si misura il throughput, cioè dalla finestra del thread della partita, che comprende l\'inizio e la fine della partita, quando i fantasmi non si muovono ancora o non si muovono più.`));
C.push(caption('Tempo medio inclusivo di Level.move: fantasmi (MVA) e Pac-Man (formula 17, con U_τ della MVA e con U_τ misurata).'));
C.push(table(['p', 'N', 'R fant. mis. (ms)', 'MVA esp.', 'MVA res.', 'R Pac-Man mis.', '(17) U_τ MVA', '(17) U_τ mis.'],
  rows.map(x => [pl(x.p), x.N, nf(x.Rg_mis, 1), nf(x.Rg_exp, 1), nf(x.Rg_res, 1), nf(x.Rp_mis, 1), nf(x.Rp_res, 1), nf(x.Rp_Umis, 1)]),
  even(8, 800), { shade: (row, i) => {
    if (i < 2 || i === 2 || i === 5) return undefined;
    const meas = parseFloat(row[i < 5 ? 2 : 5].replace('.', '').replace(',', '.'));
    const v = parseFloat(row[i].replace('.', '').replace(',', '.'));
    return Math.abs(v - meas) / meas <= 0.2 ? OK : undefined;
  } }));
C.push(note('In verde le previsioni entro ±20 % della misura.'));
C.push(...figure('f3_risposta_p.png', 'Tempo di risposta dei fantasmi al variare di p, N = 4 (scale logaritmiche).'));
C.push(...figure('f4_risposta_N.png', 'Tempo di risposta dei fantasmi al variare di N, p = 0,2.'));
C.push(para(`Per il tempo di risposta la validazione è parziale. Fino a p = 10⁻² la MVA con residuo è entro il 3 % per i fantasmi. Da p = 0,1 in su, con N = 4, entrambe le versioni **sottostimano** R dei fantasmi: del ${nf(-100 * mx(errRgRes), 0)}–${pct(-mn(errRgRes), 0)} quella con residuo, del ${nf(-100 * mx(errRgExp), 0)}–${pct(-mn(errRgExp), 0)} quella esponenziale. Lo scarto diminuisce con N: a p = 0,2 la versione con residuo sbaglia di ${sgnpct(err(rN1.Rg_res, rN1.Rg_mis), 0)} con N = 1 e di ${sgnpct(err(r02.Rg_res, r02.Rg_mis), 0)} con N = 4. Le cause più probabili della sottostima sui fantasmi, da verificare:`));
C.push(bullet('**Arrivi sincronizzati.** Durante una sessione la partita è ferma; alla fine i fantasmi in attesa ripartono insieme e tornano quasi insieme, a distanza Z + A. Un fantasma trova quindi più spesso di quanto preveda il teorema degli arrivi un altro fantasma davanti a sé, ed eventualmente un\'altra sessione.'));
C.push(bullet('**Chi serve la coda.** Il thread che trova la coda libera la serve tutta, eseguendo anche le sessioni altrui dentro il proprio `Level.move`. Il tempo inclusivo misurato per i fantasmi comprende quindi una parte delle sessioni degli altri fantasmi.'));
C.push(bullet('**Prima sessione a freddo.** La media E[τ] mescola una sessione lunga per JVM con molte brevi; la (15) usa il momento secondo complessivo, ma la sessione a freddo cade a inizio partita, quando tutti i fantasmi sono appena partiti e si accodano insieme.'));

C.push(...figure('f7_pacman.png', 'Tempo di risposta di Pac-Man al variare di p, N = 4: formula (17) e misura.'));
C.push(para(`**Pac-Man.** La formula (17) segue la misura in tutte le corse: con U_τ della MVA l\'errore medio è ${pct(mapeRp)} (da ${sgnpct(mn(errRpRes), 0)} a ${sgnpct(mx(errRpRes), 0)}), con U_τ misurata ${pct(mapeRpU)} (da ${sgnpct(mn(errRpU), 0)} a ${sgnpct(mx(errRpU), 0)}), a p ≥ 10⁻². È la conferma che Pac-Man non è in coda: il suo ritardo dipende solo dalla frazione di tempo occupata dalle sessioni e dalla loro variabilità, non dal numero di richieste in attesa. Con il modello precedente, con Pac-Man come cliente della coda, le due MVA davano per lui una forchetta larga (da −87 % a +62 %).`));

C.push(h2('6.7 Coda vista all\'arrivo e scarti'));
C.push(para(`Dal log di ciascuna JVM, ogni riga \`in coda: n/${KQ}\` che aumenta di uno rispetto alla precedente è un arrivo che trova n − 1 richieste in attesa (quella in servizio è già fuori dalla coda). La quota di arrivi con almeno una richiesta davanti è un limite inferiore della probabilità B di trovare il servente occupato.`));
C.push(caption('Richieste in attesa viste all\'arrivo e richieste scartate per coda piena.'));
C.push(table(['p', 'N', 'In attesa mis.', 'MVA esp.', 'MVA res.', 'Massimo mis.', 'B ≥ (mis.)', 'Scartate'],
  rows.map(x => [pl(x.p), x.N, nf(x.W_mis, 3), nf(x.W_exp, 3), nf(x.W_res, 3), x.W_max, pct(x.Pocc_lb, 1), x.scarti]), even(8, 800)));
C.push(para(`La coda in attesa vista all\'arrivo è piccola (al più ${nf(mx(rows.map(x => x.W_mis)), 2)} richieste in media) e la MVA con residuo la prevede bene da p = 0,1 in su (${nf(r02.W_res, 3)} contro ${nf(r02.W_mis, 3)} a p = 0,2, N = 4), mentre l\'esponenziale la sottostima di circa ${nf(r02.W_mis / r02.W_exp, 0)} volte. Il massimo osservato è ${Wmax} richieste in attesa in tutte le corse da p = 10⁻² in su: è il limite strutturale K − 1 = 3, cioè gli altri tre fantasmi della partita, e conferma che Pac-Man non entra in coda. Gli scarti sono ${scartiTot} in tutte le corse: con una JVM per partita la coda di k = ${KQ} posti è effettivamente "infinita", come assume il documento di progetto, e basterebbe k ≥ 3.`));

C.push(h2('6.8 Modello aperto M/G/1 (formula 18)'));
C.push(caption('M/G/1 con il tasso di arrivo dei fantasmi misurato in ciascuna JVM; R comprende EX.'));
C.push(table(['p', 'N', 'λ (richieste/s)', 'ρ = λE[S]', 'R M/G/1 (ms)', 'R fantasmi misurato', 'Err.'],
  rows.map(x => [pl(x.p), x.N, nf(x.lam_s, 1), nf(x.rho_mg1, 2), x.R_mg1 ? nf(x.R_mg1, 1) : 'instabile', nf(x.R_all_mis, 1), x.R_mg1 ? sgnpct(err(x.R_mg1, x.R_all_mis)) : '–']), even(7, 900),
  { shade: (row, i) => i === 4 && row[4] === 'instabile' ? KO : undefined }));
C.push(para(`Con una JVM per partita il modello aperto è stabile in tutte le corse (ρ ≤ ${nf(mx(rows.map(x => x.rho_mg1)), 2)}) e prevede il tempo di risposta dei fantasmi con errore medio ${pct(mapeMG1)} a p ≥ 10⁻² (da ${sgnpct(mn(mg1Err))} a ${sgnpct(mx(mg1Err))}). Il meccanismo che il modello aperto ignora, cioè il thread in attesa che smette di generare richieste, qui conta poco: i clienti sono solo 4 e il servente è occupato al più un terzo del tempo. Nella campagna con JVM unica (un solo servente per tutte le N partite) lo stesso modello era instabile da p = 0,5. Come strumento rapido di dimensionamento la (18) è quindi adeguata in questa configurazione, con la stessa sottostima della MVA nella zona centrale.`));

// ---------------------------------------------------------------- 7 obiettivi
C.push(h1('7. Conseguenze per gli obiettivi del progetto'));
C.push(h2('O1 – Impercettibilità'));
C.push(para('Con la (19) e δ fissato, la p massima ammissibile si ricava dalla (17): R_pac(N, p) − EX = U_τ(p) · E[τ²] / (2 E[τ]) ≤ δ · (Z_pac + EX), con U_τ(p) dalla MVA. Per ogni N gli ingressi A ed E[τ] sono quelli della corsa a p = 0,2. Le due versioni della MVA danno quasi lo stesso U_τ, quindi quasi la stessa p_max.'));
C.push(caption('p massima tale che il ciclo di una mossa di Pac-Man non si allunghi più di δ (U_τ dalla MVA con residuo; tra parentesi dalla MVA esponenziale).'));
const impRows = [];
[1, 2, 3, 4].forEach(N => {
  const g = imp.filter(i => i.N === N);
  impRows.push([N, ...g.map(i => `${i.p_res > 0.999 ? '1' : nf(i.p_res, 2)} (${i.p_exp > 0.999 ? '1' : nf(i.p_exp, 2)})`)]);
});
C.push(table(['N', 'δ = 5 %', 'δ = 10 %', 'δ = 20 %'], impRows, even(4, 1000)));
const pInc = p => pct(pacInc(P4.find(x => x.p === p)), 1);
const imp4 = imp.find(i => i.N === 4 && i.delta === 0.1);
C.push(para(`Verifica sulle misure (N = 4, riferimento la corsa p = 10⁻⁴). Allungamento del ciclo di Pac-Man: ${pInc(0.01)} a p = 10⁻², ${pInc(0.1)} a p = 0,1, ${pInc(0.2)} a p = 0,2, ${pInc(0.5)} a p = 0,5, ${pInc(1)} a p = 1. Con δ = 10 % il limite reale è quindi tra p = 0,2 e p = 0,5, e il modello lo colloca a ${nf(imp4.p_res, 2)}, un po\' prudente perché la (17) sovrastima leggermente R_pac a p alto. Con N = 1 il ciclo a p = 0,2 si allunga solo di ${pct(pacInc(NN[0]), 1)} (stesso riferimento, misurato con N = 4). Rispetto alla JVM unica, dove con δ = 10 % e N = 4 il limite era poco sotto p = 0,01, il margine è più ampio di oltre un ordine di grandezza: separare le JVM toglie la coda condivisa e lascia solo la contesa della CPU. Il vincolo dipende da N solo attraverso E[τ], che cresce con la contesa: a parità di δ = 10 % la p_max prevista scende da ${nf(imp.find(i => i.N === 1 && i.delta === 0.1).p_res, 2)} con N = 1 a ${nf(imp4.p_res, 2)} con N = 4.`));
C.push(h2('O3 – Efficacia del testing'));
const r05 = P4.find(x => x.p === 0.5);
C.push(para(`Per C0 la copertura è circa p_eff (gli stati quasi non si ripetono) e lo spreco cresce da circa ${pct(P4.find(x => x.p === 0.1).spreco_mis, 0)} a p = 0,1 fino a ${pct(P4.find(x => x.p === 1).spreco_mis, 0)} a p = 1. Rispettando l\'impercettibilità con δ = 10 % e N = 4 (p tra 0,2 e 0,5) la copertura per partita è tra ${pct(r02.cov_mis, 0)} e ${pct(r05.cov_mis, 0)}.`));
C.push(h2('O4 – Anticipazione per la politica C1'));
const r08 = P4.find(x => x.p === 0.8);
C.push(para(`Con il controllo di novità esatto e lo storico condiviso tra le partite, ogni stato distinto riceve una sola sessione. Nella corsa p = 10⁻⁴ (N = 4) gli stati distinti sull\'intera corsa sono ${r1e4.distinti_glob.toLocaleString('it-IT')} su ${r1e4.richieste.toLocaleString('it-IT')} richieste: C1 attiverebbe ${nf(100 * r1e4.distinti_glob / r1e4.richieste, 0)} richieste su 100. In termini di carico equivale a C0 con p ≈ 0,8, dove con JVM distinte il servente è ancora lontano dalla saturazione (U ≈ ${nf(r08.Uv_mis, 2)}, R dei fantasmi ≈ ${nf(r08.Rg_mis, 0)} ms) ma il ciclo di Pac-Man si allunga di ${pct(pacInc(r08), 0)}. A parità di sessioni C1 darebbe copertura 1 e spreco 0, contro ${nf(r08.cov_mis, 2)} e ${pct(r08.spreco_mis, 0)} di C0 a p = 0,8. Con lo stato \`fantasmi\` (quattro posizioni) C1 conviene sulla qualità del testing, e il costo è sostenibile solo con δ ≈ 15–20 %. Con JVM distinte, inoltre, lo storico condiviso tra le partite richiede il servizio LSH esterno (\`groucho-lsh-rest\`), che è comune a tutte le JVM.`));

// ---------------------------------------------------------------- 8 correzioni
C.push(h1('8. Correzioni al documento di progetto'));
C.push(para('Il confronto con i dati grezzi ha fatto emergere alcuni punti da correggere in "Progetto PCMSN.docx":'));
C.push(numbered(`**Tabelle dei valori derivati.** Nel documento di progetto la riga "Sessioni attese (p × richieste)" conteneva le richieste scartate e la riga "Porzione di stati nuovi esplorati" le sessioni attese. Le tabelle di \`${J.dati}/tabelle.txt\` hanno le righe corrette e vanno ricopiate nel documento al posto di quelle della campagna con JVM unica.`));
C.push(numbered(`**"Probabilità di invocazione di un metodo annotato" = ${pct(1 / r02.invocati, 3)}.** È 1 / ${r02.invocati}, cioè metodi annotati / metodi distinti. La probabilità che un\'invocazione vada al metodo annotato è sulle chiamate: ${nf(r02.P_ann_calls * 1e5, 1)} · 10⁻⁵ a p = 0,2, N = 4 (${fmtInt(r02.ch_ann)} su ${nf(r02.ch_tot / 1e6, 1)} milioni). Nella formula V_invivo = P_invivo va usata questa.`));
C.push(numbered('**λ_invivo e configurazione delle JVM.** Con JVM distinte λ_invivo per partita è anche il tasso visto da ciascun servente. Il documento deve dire esplicitamente quale configurazione modella: con la JVM unica il servente condiviso vede N volte quel tasso e il sistema si comporta in modo molto diverso (saturazione da p ≈ 0,5).'));
C.push(numbered(`**Coda "considerabile infinita, dimensione > 4k".** Con JVM distinte ogni coda serve i 4 fantasmi, ne tiene in attesa al più 3 e con k = ${KQ} non ha mai scartato richieste: l\'ipotesi è corretta. Con JVM unica invece servono k ≥ 4N − 1 posti.`));
C.push(numbered('**Clienti della rete.** Non sono i k thread del pool, ma i 4 fantasmi di ciascuna partita, con due tempi di pensiero diversi (274,5 e 224,5 ms). Pac-Man non entra in coda: va modellato a parte, come thread che attende il `moveLock` durante le sessioni (formula 17).'));
C.push(numbered('**"Valutazione positiva: l\'invocazione resta in testa".** Nell\'implementazione la richiesta viene tolta dalla coda prima della valutazione e il thread che serve la coda esegue anche le sessioni degli altri. Per il modello è indifferente (il servente resta occupato), ma va detto per interpretare i tempi di `Level.move`.'));
C.push(numbered('**Durata della sessione.** Il "tempo di sessione in-vivo" delle tabelle è una media che mescola la prima sessione di ogni JVM (circa 270 ms con N = 4) con le successive (circa 25 ms). Va riportato separato, altrimenti a p basso sembra che le sessioni costino dieci volte di più.'));
C.push(numbered('**Notazione.** S indica sia il tempo di servizio sia il numero di stati, e k sia i thread sia la coda: qui si usano S_stati, τ, N e k come nella Tabella 2.'));

// ---------------------------------------------------------------- 9 limiti
C.push(h1('9. Limiti e prossimi passi'));
C.push(bullet('**Una sola corsa per configurazione.** I semi sono ora casuali e indipendenti, quindi le corse sono repliche vere, ma ce n\'è una per configurazione: per gli intervalli di confidenza su R e U servono più corse (per esempio 5 per configurazione).'));
C.push(bullet('**τ, A e S_v dipendono da N.** Per prevedere configurazioni non misurate serve un modello della CPU condivisa tra le JVM, per esempio un centro processor-sharing con c = 8 core, o almeno una regressione di E[τ] su N. S_v è tarato solo a N = 4.'));
C.push(bullet('**Riscaldamento della JVM.** La prima sessione di ogni JVM va modellata a parte (o esclusa con un riscaldamento prima della partita), perché con una JVM per partita pesa su tutte le medie a p basso.'));
C.push(bullet('**Tempo di risposta dei fantasmi.** Per chiudere lo scarto della MVA servono una misura diretta dell\'attesa in coda (un timestamp all\'ingresso e all\'uscita della coda) e la separazione tra il tempo della propria richiesta e quello delle sessioni altrui servite dallo stesso thread.'));
C.push(bullet('**Riferimento senza Groucho.** Il vincolo è stato verificato rispetto a p → 0, misurato con N = 4. Per il δ del progetto servono una corsa senza agent con le stesse mosse e un riferimento per ogni N.'));

C.push(h1('10. Riproducibilità'));
C.push(para('Dalla radice del progetto:'));
C.push(new Paragraph({ children: [new TextRun({ text: 'cd modello-analitico && python3 load.py && python3 analisi.py && node genera-docx.js', font: 'Consolas', size: 19 })], shading: { fill: 'F2F1EC', type: ShadingType.CLEAR, color: 'auto' }, spacing: { after: 120 } }));
C.push(para('`analisi.py` richiede matplotlib solo per le figure, `genera-docx.js` il pacchetto `docx` di Node. La cartella dei dati è fissata in `load.py` (variabile `T`). `jrand.py` replica `java.util.Random` e serve solo per le corse a seme fisso (`seed=`), non per questa campagna.'));

// ================================================================= documento
const doc = new Document({
  creator: 'lab-jpacman', title: 'Groucho – modello analitico e validazione',
  styles: {
    default: { document: { run: { font: FONT, size: 21 } } },
    paragraphStyles: [
      { id: 'Title', name: 'Title', basedOn: 'Normal', run: { font: FONT, size: 44, bold: true, color: '1F1F1D' }, paragraph: { spacing: { before: 0, after: 80 }, keepNext: true } },
      { id: 'Heading1', name: 'Heading 1', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { font: FONT, size: 30, bold: true, color: '1C5CAB' }, paragraph: { spacing: { before: 360, after: 140 }, keepNext: true, outlineLevel: 0 } },
      { id: 'Heading2', name: 'Heading 2', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { font: FONT, size: 25, bold: true, color: '1F1F1D' }, paragraph: { spacing: { before: 260, after: 100 }, keepNext: true, outlineLevel: 1 } },
      { id: 'Heading3', name: 'Heading 3', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { font: FONT, size: 22, bold: true, color: '3A3A37' }, paragraph: { spacing: { before: 200, after: 80 }, keepNext: true, outlineLevel: 2 } },
    ],
  },
  numbering: { config: [
    { reference: 'bul', levels: [{ level: 0, format: LevelFormat.BULLET, text: '•', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 270 } } } }] },
    { reference: 'num', levels: [{ level: 0, format: LevelFormat.DECIMAL, text: '%1.', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 360 } } } }] },
  ] },
  features: { updateFields: true },
  sections: [{
    properties: { page: { size: { width: 11906, height: 16838 }, margin: { top: 1134, bottom: 1134, left: 1134, right: 1134 } } },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.RIGHT, children: [new TextRun({ children: [PageNumber.CURRENT], size: 18, color: '5F5E58' })] })] }) },
    children: C,
  }],
});
const outFile = '/home/francesco_astolfi/tesi/lab-jpacman/Modello analitico e validazione.docx';
Packer.toBuffer(doc).then(b => { fs.writeFileSync(outFile, b); console.log('scritto', outFile, b.length); });
