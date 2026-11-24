#!/usr/bin/env python3
"""
Genera TABELLE.xlsx e TABELLE.md dalle misure correnti.

Dati principali, JVM distinte: tabelle/20261115-203116/  (una JVM per partita, k=10, seme casuale)
Confronto, JVM unica:          l'ultima campagna completa con jvm=unica in tabelle/ (tutte le p),
                               oppure quella passata come argomento
JVM unica precedente:          tabelle/20261113-135205/  (k=16, seed=42), in un foglio a parte

Le colonne N della tabella 2 sono quelle di n= della campagna (parametri.txt).

Uso: python3 genera-tabelle.py [tabelle/<data> della campagna JVM unica]
Prerequisiti: pip install openpyxl
"""

import csv
import statistics
import sys
from pathlib import Path

try:
    import openpyxl
    from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
    from openpyxl.utils import get_column_letter
except ImportError:
    raise SystemExit("pip install openpyxl")

HERE     = Path(__file__).resolve().parent
UNICA_PRECEDENTE = HERE / "tabelle" / "20261113-135205"
DISTINTE = HERE / "tabelle" / "20261115-203116"
OUTPUT   = HERE / "TABELLE.xlsx"
OUTPUT_MD = HERE / "TABELLE.md"

P_COLS = ["0.0001", "0.001", "0.01", "0.1", "0.2", "0.5", "0.6", "0.7", "0.8", "0.9", "1"]
PT     = "0.2"

P_LABELS = {
    "0.0001": "p=10⁻⁴", "0.001": "p=10⁻³", "0.01": "p=10⁻²",
    "0.1": "p=0.1", "0.2": "p=0.2", "0.5": "p=0.5",
    "0.6": "p=0.6", "0.7": "p=0.7", "0.8": "p=0.8",
    "0.9": "p=0.9", "1": "p=1",
}

# ── lettura dati ────────────────────────────────────────────────────────────

def kv(path):
    """Legge file chiave=valore, restituisce dict."""
    d = {}
    try:
        with open(path) as f:
            for line in f:
                k, _, v = line.strip().partition("=")
                if v.strip():
                    d[k.strip()] = v.strip()
    except FileNotFoundError:
        pass
    return d

def leggi_corse(tabella_dir):
    """Dict 'p=X paralleli=N' → Path della directory di misure."""
    out = {}
    try:
        with open(tabella_dir / "corse.txt") as f:
            for line in f:
                parts = line.rstrip("\n").split("\t")
                if len(parts) >= 2:
                    out[parts[0]] = Path(parts[1])
    except FileNotFoundError:
        pass
    return out

def costanti(tabella_dir):
    """costanti.csv: CSV 'grandezza,valore' (non chiave=valore)."""
    try:
        with open(tabella_dir / "costanti.csv") as f:
            return {r["grandezza"]: r["valore"] for r in csv.DictReader(f)}
    except FileNotFoundError:
        return {}

def comando(tabella_dir):
    """Comando tabelle.sh ricostruito da parametri.txt."""
    m = {}
    try:
        for line in open(tabella_dir / "parametri.txt"):
            k, _, v = line.strip().partition("=")
            m[k] = v.strip("()").replace("'", "").split()
    except FileNotFoundError:
        return ""
    g = lambda k: " ".join(m.get(k, []))
    extra = (" " + g("EXTRA")) if g("EXTRA") else ""
    return (f'./tabelle.sh partite={g("PARTITE")} thread={g("THREAD")} p="{g("LISTA_P")}" '
            f'n="{g("LISTA_N")}" pt={g("PT")} {g("SESSION")}{extra}')

def parametri(tabella_dir):
    """parametri.txt di tabelle.sh: dict chiave -> lista di valori."""
    m = {}
    try:
        for line in open(tabella_dir / "parametri.txt"):
            k, _, v = line.strip().partition("=")
            m[k] = v.strip("()").replace("'", "").split()
    except FileNotFoundError:
        pass
    return m

def n_cols(tabella_dir):
    """Le colonne N della tabella 2: i valori di n= della campagna."""
    return [int(n) for n in parametri(tabella_dir).get("LISTA_N", [])] or [1, 2, 3, 4]

def extra(tabella_dir, nome, predefinito):
    """Valore di un parametro di misure.sh passato a tabelle.sh (k=, seed=)."""
    for a in parametri(tabella_dir).get("EXTRA", []):
        if a.startswith(nome + "="):
            return a.split("=", 1)[1]
    return predefinito

def ultima_unica():
    """L'ultima campagna con jvm=unica che ha tutte le colonne p della tabella 1."""
    for d in sorted((HERE / "tabelle").iterdir(), reverse=True):
        m = parametri(d)
        if "jvm=unica" in m.get("EXTRA", []) and set(P_COLS) <= set(m.get("LISTA_P", [])) \
                and (d / "corse.txt").is_file():
            return d
    return UNICA_PRECEDENTE

UNICA = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ultima_unica()

def descr_campagna(tabella_dir):
    k = extra(tabella_dir, "k", "10")
    seed = extra(tabella_dir, "seed", None)
    return f"k={k}, " + (f"seed={seed}" if seed else "seme casuale")

def prima_e_successive(misure_dir):
    """Durata media della prima sessione di ogni partita e delle successive (ms)."""
    prime, dopo = [], []
    for f in sorted((misure_dir / "partite").glob("*/durate.txt")):
        t = [float(x) for x in open(f) if x.strip()]
        if t:
            prime.append(t[0]); dopo.extend(t[1:])
    return (statistics.mean(prime) if prime else None, statistics.mean(dopo) if dopo else None)

def mediana_sessioni(misure_dir):
    try:
        with open(misure_dir / "durate.txt") as f:
            vals = [float(l) for l in f if l.strip()]
        return statistics.median(vals) if vals else None
    except FileNotFoundError:
        return None

def scartate_totali(misure_dir):
    try:
        with open(misure_dir / "partite.csv") as f:
            return sum(int(r["scartate"]) for r in csv.DictReader(f))
    except (FileNotFoundError, KeyError):
        return 0

class Dati:
    """Metriche di una configurazione (p, paralleli)."""
    __slots__ = ("freq", "freqAnn", "tempoUs", "sessioni", "sessPart",
                 "durata_media", "statiNuovi", "richieste", "chiamateAnn",
                 "mediana", "scartate", "lambda_inv", "prima", "successive")

    def __init__(self, m, misure_dir):
        def f(k):
            v = m.get(k)
            return float(v) if v else 0.0
        def i(k):
            v = m.get(k)
            return int(v) if v else 0

        self.freq         = f("freq")
        self.freqAnn      = f("freqAnnotati")
        self.tempoUs      = f("tempoMetodoUs")
        self.sessioni     = i("sessioni")
        self.sessPart     = f("sessioniPerPartita")
        self.durata_media = f("durataSessioneMs") if m.get("durataSessioneMs") else None
        self.statiNuovi   = f("statiNuovi")
        self.richieste    = i("richieste")
        self.chiamateAnn  = i("chiamateAnnotati")
        self.mediana      = mediana_sessioni(misure_dir) if misure_dir else None
        self.scartate     = scartate_totali(misure_dir) if misure_dir else 0
        self.prima, self.successive = prima_e_successive(misure_dir) if misure_dir else (None, None)
        # λinvivo = freqAnnotati × sessioni / chiamateAnnotati  [sessioni/s]
        if self.chiamateAnn > 0 and self.sessioni > 0:
            self.lambda_inv = self.freqAnn * self.sessioni / self.chiamateAnn
        else:
            self.lambda_inv = None

def carica(tabella_dir, p, paralleli, opzionale=False):
    """Con opzionale=True restituisce None se la campagna non ha questa configurazione."""
    chiave = f"p={p} paralleli={paralleli}"
    f = tabella_dir / "misure" / f"p={p},paralleli={paralleli}.txt"
    if opzionale and not f.is_file():
        return None
    m = kv(f)
    md = leggi_corse(tabella_dir).get(chiave)
    if md is not None and not md.is_dir():
        md = None
    d = Dati(m, md)
    if md is None:
        # Directory di misure/ cancellata: i valori che servono di lei vengono dal TABELLE.xlsx precedente
        vecchi = PRECEDENTI.get(tabella_dir.name, {})
        col = vecchi.get(P_LABELS[p]) if paralleli == 4 else None
        if col is None and p == PT:
            col = vecchi.get(f"N={paralleli}")
        col = col or {}
        d.mediana    = col.get("Tempo sessione in-vivo, mediana (ms)")
        d.prima      = col.get("Prima sessione di ogni JVM, media (ms)")
        d.successive = col.get("Sessioni successive, media (ms)")
        d.scartate   = col.get("Richieste scartate (coda piena)") or 0
    return d

def leggi_precedenti():
    """Dal TABELLE.xlsx esistente: nome campagna -> intestazione colonna -> etichetta riga -> valore."""
    out = {}
    try:
        wb = openpyxl.load_workbook(OUTPUT, data_only=True)
    except FileNotFoundError:
        return out
    for ws in wb:
        titolo = str(ws["A1"].value or "")
        if not titolo.startswith("Dati: tabelle/"):
            continue
        nome = titolo[len("Dati: tabelle/"):].split()[0]
        camp = out.setdefault(nome, {})
        intest = None
        for row in ws.iter_rows(values_only=True):
            if row[0] == "Grandezza":
                intest = row[1:]
            elif row[0] is None:
                intest = None
            elif intest:
                for h, v in zip(intest, row[1:]):
                    if h is not None:
                        camp.setdefault(h, {}).setdefault(row[0], v if isinstance(v, (int, float)) else None)
    return out

PRECEDENTI = leggi_precedenti()

# ── stili ────────────────────────────────────────────────────────────────────

COL_HEADER = "1F3864"   # blu scuro intestazioni
COL_HL     = "D6E4F7"   # azzurro righe importanti
COL_LABEL  = "F2F2F2"   # grigio etichette righe importanti
COL_WHITE  = "FFFFFF"

def _fill(hex_col):
    return PatternFill("solid", fgColor=hex_col)

THIN_BORDER = Border(
    left=Side(style="thin", color="BFBFBF"),
    right=Side(style="thin", color="BFBFBF"),
    top=Side(style="thin", color="BFBFBF"),
    bottom=Side(style="thin", color="BFBFBF"),
)

# ── costruttore foglio ────────────────────────────────────────────────────────

class Foglio:
    def __init__(self, ws, label_width=42):
        self.ws  = ws
        self.row = 1
        ws.column_dimensions["A"].width = label_width
        for col in range(2, 18):
            ws.column_dimensions[get_column_letter(col)].width = 12
        ws.freeze_panes = None

    # ── navigazione ─────────────────────────────────────────────────────────

    def skip(self, n=1):
        self.row += n

    # ── testo libero ────────────────────────────────────────────────────────

    def titolo(self, testo, size=12):
        c = self.ws.cell(self.row, 1, testo)
        c.font = Font(bold=True, size=size)
        self.row += 1

    def sottotitolo(self, testo):
        c = self.ws.cell(self.row, 1, testo)
        c.font = Font(italic=True, size=9, color="595959")
        self.row += 1

    # ── intestazione colonne ─────────────────────────────────────────────────

    def intestazioni(self, etichette, da_col=2):
        ws = self.ws
        # cella angolo
        c = ws.cell(self.row, 1, "Grandezza")
        c.font = Font(bold=True, color=COL_WHITE)
        c.fill = _fill(COL_HEADER)
        c.alignment = Alignment(horizontal="left")
        c.border = THIN_BORDER
        for ci, lbl in enumerate(etichette, da_col):
            c = ws.cell(self.row, ci, lbl)
            c.font = Font(bold=True, color=COL_WHITE)
            c.fill = _fill(COL_HEADER)
            c.alignment = Alignment(horizontal="center")
            c.border = THIN_BORDER
        self.row += 1

    # ── riga dati ────────────────────────────────────────────────────────────

    def riga(self, label, vals, fmt="#,##0.0", bold=False, importante=False):
        ws = self.ws
        fill_label = _fill(COL_LABEL) if importante else None
        fill_val   = _fill(COL_HL)    if importante else None

        lc = ws.cell(self.row, 1, label)
        lc.font = Font(bold=bold)
        lc.border = THIN_BORDER
        if fill_label:
            lc.fill = fill_label

        for ci, v in enumerate(vals, 2):
            c = ws.cell(self.row, ci)
            c.border = THIN_BORDER
            if fill_val:
                c.fill = fill_val
            if v is None:
                c.value = "–"
                c.alignment = Alignment(horizontal="center")
                c.font = Font(color="808080")
            else:
                c.value = v
                c.number_format = fmt
                c.alignment = Alignment(horizontal="right")
                if bold:
                    c.font = Font(bold=True)
        self.row += 1

    # ── riga chiave-valore (sezione costanti) ────────────────────────────────

    def kv(self, label, val, bold=False):
        ws = self.ws
        lc = ws.cell(self.row, 1, label)
        lc.font = Font(bold=bold)
        vc = ws.cell(self.row, 2, val)
        vc.alignment = Alignment(horizontal="right")
        if bold:
            vc.font = Font(bold=True)
        self.row += 1

# ── scrittura foglio generico ────────────────────────────────────────────────

def descr(jvm_label, tabella_dir):
    if jvm_label == "JVM distinte":
        return (f"JVM distinte (una per partita, al massimo N insieme), {descr_campagna(tabella_dir)}",
                "N partite in parallelo, ognuna nella propria JVM")
    return (f"JVM unica (pool di N thread), {descr_campagna(tabella_dir)}", "N thread nel pool della JVM unica")


def righe_p(dp, prima_successive):
    R = [
        ("λ: tasso di invocazione metodi (1/s)", lambda d, p: d.freq, "#,##0", True),
        ("λinvivo: tasso di invocazione metodi in-vivo (1/s)", lambda d, p: d.lambda_inv, "#,##0.00", True),
        ("E(Tesecuzione): tempo di esecuzione di un metodo (µs)", lambda d, p: d.tempoUs, "#,##0.00", True),
        ("Frequenza metodi annotati/s", lambda d, p: d.freqAnn, "#,##0.000", False),
        ("Tempo sessione in-vivo, media (ms)", lambda d, p: d.durata_media if d.sessioni > 0 else None, "#,##0.0", True),
        ("Tempo sessione in-vivo, mediana (ms)", lambda d, p: d.mediana if d.sessioni > 0 else None, "#,##0.0", False),
    ]
    if prima_successive:
        R += [("Prima sessione di ogni JVM, media (ms)", lambda d, p: d.prima, "#,##0.0", False),
              ("Sessioni successive, media (ms)", lambda d, p: d.successive, "#,##0.0", False)]
    R += [
        ("Numero di sessioni in-vivo lanciate", lambda d, p: d.sessioni, "#,##0", True),
        ("Sessioni per partita", lambda d, p: d.sessPart, "#,##0.00", False),
        ("Sessioni attese (p × richieste valutate)", lambda d, p: round(float(p) * d.richieste, 1), "#,##0.0", False),
        ("Porzione di stati nuovi esplorati (%)", lambda d, p: d.statiNuovi * 100, '#,##0.0"%"', True),
        ("Richieste valutate", lambda d, p: d.richieste, "#,##0", False),
        ("Richieste scartate (coda piena)", lambda d, p: d.scartate, "#,##0", False),
    ]
    return R


def scrivi_foglio(wb, nome, tabella_dir, jvm_label):
    ws = wb.create_sheet(nome)
    f  = Foglio(ws)
    dsc, dscN = descr(jvm_label, tabella_dir)
    ps = jvm_label == "JVM distinte"
    N_COLS = n_cols(tabella_dir)

    f.titolo(f"Dati: {tabella_dir.relative_to(HERE)}  —  {dsc}")
    f.sottotitolo(comando(tabella_dir))
    f.skip()

    # ── Costanti ─────────────────────────────────────────────────────────────
    f.titolo("Costanti")
    m = costanti(tabella_dir)
    f.kv("Thread nel pool / partite in parallelo",       m.get("Thread in parallelo", 4))
    f.kv("Numero partite per corsa",                     m.get("Numero partite", 50))
    f.kv("Numero metodi annotati",                       m.get("Numero metodi annotati", ""))
    f.kv("Numero totale di metodi invocati",             m.get("Numero totale di metodi invocati", ""))
    f.kv("Prob. di invocazione di un metodo annotato",   m.get("Prob invocazione metodo annotato", ""))
    f.kv("λ: frequenza metodi/s",                        m.get("lambda: Frequenza metodi/s", ""),        bold=True)
    f.kv("Frequenza metodi annotati/s",                  m.get("Frequenza metodi annotati/s", ""))
    f.kv("E(Tesecuzione): tempo di esecuzione metodo",   m.get("E(Tesecuzione): Tempo esecuzione metodo", ""), bold=True)
    f.kv("Pt (tabella 2)",                               PT)
    f.skip()

    # ── Tabella 1: p variabile ────────────────────────────────────────────────
    f.titolo("Tabella 1 — Al variare della probabilità di attivazione p", size=11)
    f.sottotitolo(f"{dsc}, N=4, 50 partite per colonna.")
    f.intestazioni([P_LABELS[p] for p in P_COLS])
    dp = {p: carica(tabella_dir, p, 4) for p in P_COLS}
    for label, fn, fmt, imp in righe_p(dp, ps):
        f.riga(label, [fn(dp[p], p) for p in P_COLS], fmt, bold=imp, importante=imp)
    f.skip()

    # ── Tabella 2: N variabile ────────────────────────────────────────────────
    f.titolo(f"Tabella 2 — Al variare di N ({dscN}), Pt = {PT}", size=11)
    f.sottotitolo(f"{dsc}, 50 partite per colonna.")
    f.intestazioni([f"N={n}" for n in N_COLS])
    dn = {n: carica(tabella_dir, PT, n) for n in N_COLS}
    for label, fn, fmt, imp in righe_p(dn, ps):
        f.riga(label.replace("(p × ", "(Pt × "), [fn(dn[n], PT) for n in N_COLS], fmt, bold=imp, importante=imp)


def foglio_confronto(wb):
    ws = wb.create_sheet("Confronto JVM")
    f  = Foglio(ws)

    f.titolo("Confronto JVM distinte vs JVM unica  (Pt = 0.2, 50 partite per colonna)")
    f.sottotitolo(f"JVM distinte ({DISTINTE.name}): {descr_campagna(DISTINTE)}, ogni partita nella propria JVM.  "
                  f"JVM unica ({UNICA.name}): {descr_campagna(UNICA)}, tutte le partite nella stessa JVM.  "
                  "– = configurazione non misurata in quella campagna.")
    f.skip()
    N_COLS = sorted(set(n_cols(DISTINTE)) | set(n_cols(UNICA)))

    metriche = [
        ("λ: tasso di invocazione metodi (1/s)",             "freq",        "#,##0",    True),
        ("E(Tesecuzione): tempo di esecuzione (µs)",          "tempoUs",     "#,##0.00", True),
        ("Tempo sessione in-vivo, media (ms)",                "durata_media","#,##0.0",  True),
        ("Sessioni lanciate",                                 "sessioni",    "#,##0",    False),
        ("Richieste scartate (coda piena)",                   "scartate",    "#,##0",    False),
    ]

    f.intestazioni([f"N={n}" for n in N_COLS])
    for label, attr, fmt, bold in metriche:
        d_dist = [carica(DISTINTE, PT, n, opzionale=True) for n in N_COLS]
        d_unic = [carica(UNICA,    PT, n, opzionale=True) for n in N_COLS]
        f.riga(f"{label}  —  JVM distinte",
               [getattr(d, attr) if d else None for d in d_dist], fmt, bold=bold)
        f.riga(f"{label}  —  JVM unica",
               [getattr(d, attr) if d else None for d in d_unic], fmt, bold=bold, importante=True)
        f.skip()


# ── TABELLE.md ───────────────────────────────────────────────────────────────

def _n(v, dg=0):
    """Numero come in TABELLE.md: migliaia separate da spazio, punto decimale."""
    if v is None:
        return "–"
    t = f"{v:,.{dg}f}".replace(",", " ")
    return t

def _tab(intest, righe):
    out = ["| | " + " | ".join(intest) + " |", "|---|" + "---:|" * len(intest)]
    out += ["| " + " | ".join(r) + " |" for r in righe]
    return "\n".join(out)

MD_LABEL = {
    "λ: tasso di invocazione metodi (1/s)": "**λ: tasso di invocazione metodi (1/s)**",
    "λinvivo: tasso di invocazione metodi in-vivo (1/s)": "**λ<sub>invivo</sub>: tasso di invocazione metodi in-vivo (1/s)**",
    "E(Tesecuzione): tempo di esecuzione di un metodo (µs)": "**E(T<sub>esecuzione</sub>): tempo di esecuzione di un metodo (µs)**",
}
MD_DG = {"#,##0": 0, "#,##0.0": 1, "#,##0.00": 2, "#,##0.000": 2, '#,##0.0"%"': 1}

def _righe_md(dati, chiavi, pt=None):
    righe = []
    for label, fn, fmt, imp in righe_p(dati, True):
        lab = MD_LABEL.get(label, f"**{label}**" if imp else label)
        if pt is not None:
            lab = lab.replace("(p × ", "(P<sub>t</sub> × ")
        vals = [fn(dati[k], pt if pt is not None else k) for k in chiavi]
        suf = " %" if fmt.endswith('"%"') else ""
        righe.append([lab] + [(_n(v, MD_DG[fmt]) + suf) if v is not None else "–" for v in vals])
    return righe


def scrivi_md():
    c = costanti(DISTINTE)
    dp = {p: carica(DISTINTE, p, 4) for p in P_COLS}
    NC_D, NC_U = n_cols(DISTINTE), n_cols(UNICA)
    NC = sorted(set(NC_D) | set(NC_U))
    dn = {n: carica(DISTINTE, PT, n) for n in NC_D}
    un = {n: carica(UNICA, PT, n) for n in NC_U}
    up = {p: carica(UNICA, p, 4) for p in P_COLS}
    d02 = dp[PT]
    sc_d = sum(d.scartate for d in list(dp.values()) + list(dn.values()))
    sc_u = sum(d.scartate for d in up.values())
    tot = len(P_COLS) + len(NC_D) - 1
    L = []
    w = L.append
    w("# Tabelle delle misure in-vivo\n")
    w(f"Dati: `tabelle/{DISTINTE.name}/`, prodotti da\n")
    w("```bash\n" + comando(DISTINTE) + "\n```\n")
    w("- Sessione `fantasmi`, metodo annotato `nl.tudelft.jpacman.level.Level.move`, coda k=10 con attesa (valori predefiniti).")
    w("- **JVM distinte**: ogni partita gira in una propria JVM, al massimo N insieme. Ogni JVM ha il proprio governance manager "
      "(una propria coda e una sessione alla volta) e il proprio generatore casuale con seme casuale: le estrazioni delle partite sono indipendenti.")
    w(f"- 50 partite (file di mosse) per corsa, {tot} corse, tutte le {50 * tot} partite riuscite.")
    w(f"- Nessuna richiesta scartata in nessuna corsa ({sc_d} in totale): ogni coda serve solo i 4 fantasmi della propria partita (Pac-Man non entra in coda).\n")
    w("Le tabelle sono generate da `genera-tabelle.py` (che scrive anche `TABELLE.xlsx`). "
      f"La campagna precedente con JVM unica (`tabelle/{UNICA.name}/`) è nel foglio \"JVM unica\" di `TABELLE.xlsx` e nel confronto in fondo.\n")
    w("## Costanti\n")
    w(f"Valori aggregati sulle {len(P_COLS)} corse della tabella 1 (N=4, {50 * len(P_COLS)} partite).\n")
    w("| Grandezza | Valore |\n|---|---:|")
    w(f"| Partite in parallelo (JVM) | {c.get('Thread in parallelo', 4)} |")
    w(f"| Numero partite per corsa | {c.get('Numero partite', 50)} |")
    w(f"| Numero metodi annotati | {c.get('Numero metodi annotati', '')} |")
    w(f"| Numero totale di metodi invocati | {c.get('Numero totale di metodi invocati', '')} |")
    w(f"| Probabilità di invocazione di un metodo annotato | {c.get('Prob invocazione metodo annotato', '').replace('%', ' %')} |")
    w(f"| λ: frequenza metodi/s | {_n(float(c.get('lambda: Frequenza metodi/s', 0)))} |")
    w(f"| Frequenza metodi annotati/s | {_n(float(c.get('Frequenza metodi annotati/s', 0)), 2)} |")
    w(f"| E(T<sub>esecuzione</sub>): tempo medio di esecuzione di un metodo | {c.get('E(Tesecuzione): Tempo esecuzione metodo', '').replace('us', 'µs')} |")
    w(f"| P<sub>t</sub> (tabella 2) | {PT} |\n")
    w("## Tabella 1: al variare della probabilità di attivazione p\n")
    w("JVM distinte, N=4 partite in parallelo, 50 partite per colonna.\n")
    w(_tab([P_LABELS[p] for p in P_COLS], _righe_md(dp, P_COLS)) + "\n")
    w(f"## Tabella 2: al variare delle partite in parallelo N (P<sub>t</sub> = {PT})\n")
    w("JVM distinte, 50 partite per colonna: al massimo N JVM (una per partita) girano insieme.\n")
    w(_tab([f"N={n}" for n in NC_D], _righe_md(dn, NC_D, PT)) + "\n")
    w(f"## Confronto con la JVM unica (P<sub>t</sub> = {PT})\n")
    w(f"JVM distinte: questa campagna (`tabelle/{DISTINTE.name}/`, k=10, seme casuale). "
      f"JVM unica: `tabelle/{UNICA.name}/` (tutte le partite in una JVM con un pool di N thread, una sola coda, {descr_campagna(UNICA)}). "
      "– = configurazione non misurata in quella campagna.\n")
    cmp = []
    for lab, attr, dg in [("λ (1/s)", "freq", 0), ("E(T<sub>esecuzione</sub>) (µs)", "tempoUs", 2),
                          ("Tempo sessione in-vivo, media (ms)", "durata_media", 1), ("Sessioni lanciate", "sessioni", 0)]:
        cmp.append([f"{lab}, JVM distinte"] + [_n(getattr(dn[n], attr), dg) if n in dn else "–" for n in NC])
        cmp.append([f"{lab}, JVM unica"] + [_n(getattr(un[n], attr), dg) if n in un else "–" for n in NC])
    w(_tab([f"N={n}" for n in NC], cmp) + "\n")
    nd0, nd1, nu0, nu1 = min(NC_D), max(NC_D), min(NC_U), max(NC_U)
    w(f"λ al crescere di N: con JVM distinte da {_n(dn[nd0].freq)}/s (N={nd0}) a {_n(dn[nd1].freq)}/s (N={nd1}), "
      f"con la JVM unica da {_n(un[nu0].freq)}/s (N={nu0}) a {_n(un[nu1].freq)}/s (N={nu1}). "
      + (f"Il tempo medio di sessione con N=4 è {_n(dn[4].durata_media, 1)} ms con JVM distinte e {_n(un[4].durata_media, 1)} ms con la JVM unica. "
         if 4 in dn and 4 in un else "")
      + f"Richieste scartate dalla coda nella tabella 1: {sc_u} con la JVM unica, {sc_d} con JVM distinte (tabelle 1 e 2).\n")
    w(f"## Tabella 2 con la JVM unica: al variare dei thread N (P<sub>t</sub> = {PT})\n")
    w(f"`tabelle/{UNICA.name}/`, {descr_campagna(UNICA)}, 50 partite per colonna: tutte nella stessa JVM, al massimo N insieme.\n")
    w(_tab([f"N={n}" for n in NC_U], _righe_md(un, NC_U, PT)) + "\n")
    w("## Come leggere i valori\n")
    w(f"- **Tempo sessione in-vivo**: dalla decisione di attivare la suite alla fine del rollback. La prima sessione di ogni JVM "
      f"è a freddo (caricamento delle classi, compilazione JIT) e dura circa dieci volte le successive: a p={PT}, N=4, "
      f"{_n(d02.prima, 1)} ms contro {_n(d02.successive, 1)} ms. Con una JVM per partita questo costo si paga 50 volte per corsa, "
      f"per questo la media scende al crescere di p (a p piccolo quasi ogni sessione è la prima della sua JVM) e la mediana è molto più bassa della media. "
      f"Le righe \"Prima sessione\" e \"Sessioni successive\" separano i due casi.")
    w("- **Porzione di stati nuovi esplorati**: stati distinti che hanno avuto una sessione / stati distinti richiesti nella partita, sommati sulle partite.")
    w("- **Sessioni attese**: p × richieste valutate, il valore atteso della Binomiale. Con seme casuale per ogni JVM le sessioni lanciate "
      "oscillano attorno a questo valore senza scarti sistematici.")
    w("- **λ: tasso di invocazione metodi** (frequenza metodi/s): per ogni partita, somma sui thread di chiamate / finestra di attività del thread, "
      "poi media sulle partite. Le chiamate fatte dalla suite in-vivo non sono contate. La frequenza dei metodi annotati è calcolata allo stesso modo, "
      "contando solo le chiamate a `Level.move`.")
    w("- **λ<sub>invivo</sub>: tasso di invocazione metodi in-vivo**: sessioni in-vivo lanciate al secondo, calcolate come frequenza metodi annotati/s × "
      "sessioni / chiamate ai metodi annotati, sugli stessi dati della corsa. Corrisponde a λ · P<sub>invivo</sub> con P<sub>invivo</sub> = "
      "P<sub>ann</sub> · q · p, dove P<sub>ann</sub> è la frazione delle chiamate che va a un metodo annotato, q la frazione di queste che il "
      "governance manager valuta (richieste valutate / chiamate a `Level.move`, circa 0.57) e p la probabilità di attivazione. "
      "Con JVM distinte è anche il tasso di sessioni visto da ciascun governance manager.")
    w("- **Tempo di esecuzione di un metodo**: tempo inclusivo (comprende i metodi chiamati), pesato sul numero di chiamate. È espresso in **microsecondi**.")
    w("- **Richieste scartate**: richieste arrivate quando la coda del governance manager era già piena (k=10). Ogni coda serve solo i 4 fantasmi (Pac-Man non entra in coda), "
      "quindi in attesa ci sono al più 3 richieste (massimo osservato: 3) e la coda non si riempie mai.")
    OUTPUT_MD.write_text("\n".join(L) + "\n")


def main():
    wb = openpyxl.Workbook()
    wb.remove(wb.active)

    scrivi_foglio(wb, "JVM distinte", DISTINTE, "JVM distinte")
    scrivi_foglio(wb, "JVM unica",    UNICA,    "JVM unica")
    foglio_confronto(wb)
    if UNICA_PRECEDENTE != UNICA and UNICA_PRECEDENTE.is_dir():
        scrivi_foglio(wb, "JVM unica precedente", UNICA_PRECEDENTE, "JVM unica")
    print(f"JVM distinte: {DISTINTE.name}, JVM unica: {UNICA.name} (N={n_cols(UNICA)})")

    wb.save(OUTPUT)
    print(f"Salvato: {OUTPUT}")
    scrivi_md()
    print(f"Salvato: {OUTPUT_MD}")


if __name__ == "__main__":
    main()
