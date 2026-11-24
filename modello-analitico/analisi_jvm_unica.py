"""Valori di DATI_E_FORMULE.md per la campagna con JVM UNICA e Pac-Man fuori dalla coda
(tabelle/20261117-161152): 50 partite in una sola JVM, al massimo N = 4 insieme, una sola coda
(k = 100, con attesa) e un solo servente in-vivo per tutte, p = 0,2, seed = 32, GROUCHO di
feature/history-gm.

Dal 17/11 AbstractJPacmanGovernanceManager.runInvivoTestingSession applica shouldEvaluate prima
della coda: in coda vanno solo le chiamate dei fantasmi (riga [Coda]: enqueued = chiamate dei
fantasmi a Level.move). Pac-Man esegue Level.move direttamente e aspetta solo le sessioni della
PROPRIA partita, che tengono il moveLock del suo livello.

Modello: rete chiusa con due classi nella coda condivisa,
  c=1 Blinky/Clyde/Inky (3N clienti), c=2 Pinky (N),
  domanda D = S_v + p E[tau], ritardo Z_c + A + EX;
  Pac-Man: R_pac = EX + U_own * E[tau^2] / (2 E[tau]), U_own = (X_g / N) p E[tau]
  (frazione di tempo in cui la sua partita e' in sessione).
La campagna ha una sola corsa: EX e S_v non si possono tarare su una corsa p = 1e-4 e vengono
presi dalla taratura sulla JVM unica del 13/11 (risultati_jvm_unica_20261113.json).
Scrive risultati_jvm_unica.json e stampa i valori.
Uso: python3 analisi_jvm_unica.py
"""
import csv, re, os, json, math, itertools, statistics as S
from collections import defaultdict, Counter

BASE = '/home/francesco_astolfi/tesi/lab-jpacman'
T_DIR = BASE + '/tabelle/20261117-161152'
HERE = os.path.dirname(os.path.abspath(__file__))
Z_BCI, Z_PINKY, Z_PAC = 274.5, 224.5, 100.0
CAL = json.load(open(os.path.join(HERE, 'risultati_jvm_unica_20261113.json')))
EX, SV = CAL['EX'], CAL['SV']          # tarati sulla corsa p = 1e-4, N = 4 del 13/11
T_CRIT = 2.0096                         # t di Student, 0,975 e 49 gradi di liberta'


def ratio_ci(per_game):
    """Stima del rapporto sum(t)/sum(c) sulle partite e semiampiezza dell'IC 95 %."""
    cs = [c for c, t in per_game.values() if c]; ts = [t for c, t in per_game.values() if c]
    n = len(cs); R = sum(ts) / sum(cs)
    se = math.sqrt(sum((t - R * c) ** 2 for c, t in zip(cs, ts)) / (n - 1) / n) / S.mean(cs)
    return R, T_CRIT * se


lab, d, _ = open(T_DIR + '/corse.txt').readline().rstrip('\n').split('\t')
p = float(re.search(r'p=([\d.]+)', lab).group(1)); N = int(re.search(r'paralleli=(\d+)', lab).group(1))
summ = {k: float(v) for k, v in (l.strip().split('=') for l in open(f'{T_DIR}/misure/p={p:g},paralleli={N}.txt'))}

# ---- metodi e thread
rows = list(csv.DictReader(open(d + '/tutti-metodi.csv')))
ghost_th = {(r['partita'], r['thread']) for r in rows if 'NpcMoveTask.run' in r['metodo']}
gm = defaultdict(lambda: [0.0, 0.0]); pm = defaultdict(lambda: [0.0, 0.0]); nm = [0.0, 0.0]
runs = defaultdict(lambda: [0.0, 0.0])
for r in rows:
    k = (r['partita'], r['thread']); c = float(r['chiamate']); t = float(r['tempoTotaleNs']) / 1e6
    if r['metodo'].startswith('nl.tudelft.jpacman.level.Level.move('):
        if k in ghost_th:
            gm[r['partita']][0] += c; gm[r['partita']][1] += t
        elif r['thread'].startswith('partita-'):
            pm[r['partita']][0] += c; pm[r['partita']][1] += t
    elif 'Ghost.nextMove(' in r['metodo'] and k in ghost_th:
        nm[0] += c; nm[1] += t
    elif 'NpcMoveTask.run' in r['metodo']:
        runs[k][0] += c; runs[k][1] += t
Cg = sum(v[0] for v in gm.values()); Cp = sum(v[0] for v in pm.values())
Rg, hg = ratio_ci(gm); Rp, hp = ratio_ci(pm)
A = nm[1] / nm[0]

win = {(w['partita'], w['thread']): (float(w['primaMs']), float(w['ultimaMs'])) for w in csv.DictReader(open(d + '/tutti-thread.csv'))}
gw = {k[0]: v for k, v in win.items() if k[1].startswith('partita-')}
T = (max(b for a, b in gw.values()) - min(a for a, b in gw.values())) / 1000     # orologio comune
Dsum = sum(b - a for a, b in gw.values()) / 1000                                  # somma delle durate
# partite contemporanee nel tempo
ev = sorted([(a, 1) for a, b in gw.values()] + [(b, -1) for a, b in gw.values()])
conc = defaultdict(float); c = 0; prev = None
for t, x in ev:
    if prev is not None:
        conc[c] += t - prev
    c += x; prev = t
tot = sum(conc.values()); conc = {k: v / tot for k, v in sorted(conc.items())}
Nmean = sum(k * v for k, v in conc.items())
z = [(win[k][1] - win[k][0] - v[1]) / (v[0] - 1) for k, v in runs.items() if v[0] >= 4]

# ---- sessioni
tau = [float(x) for x in open(d + '/durate.txt') if x.strip()]
tm = S.mean(tau); t2 = S.mean(x * x for x in tau)
games = [g['partita'] for g in csv.DictReader(open(d + '/partite.csv'))]
tau_game = {g: [float(x) for x in open(f'{d}/partite/{g}/durate.txt') if x.strip()] for g in games}
U_own_mis = sum(sum(v) for v in tau_game.values()) / 1000 / Dsum
first = tau[0]

# ---- richieste e stati
seqs = {g: [l.split('\t')[1:] for l in open(f'{d}/partite/{g}/richieste.tsv').read().splitlines() if l] for g in games}
Rv = sum(len(x) for x in seqs.values()); sess = sum(a == 'true' for x in seqs.values() for a, _ in x)
pe = sess / Rv
dist = covm = 0; cov_v = cov_e = var_v = 0.0; glob = set(); rep = [[0, 0], [0, 0]]
for seq in seqs.values():
    st = [x for _, x in seq]; cnt = Counter(st); dist += len(cnt); glob.update(st)
    covm += len({x for a, x in seq if a == 'true'})
    eps = Counter(st[i] for i in range(len(st)) if i == 0 or st[i] != st[i - 1])
    for n in cnt.values():
        qn = (1 - pe) ** n; cov_v += 1 - qn; var_v += qn * (1 - qn)
    cov_e += sum(1 - (1 - pe) ** n for n in eps.values())
    for i in range(len(seq) - 1):
        rep[seq[i][0] == 'true'][seq[i + 1][1] == seq[i][1]] += 1

# ---- coda
log = open(f'{d}/partite/jvm-m01/partita.log', errors='replace').read()
q = [int(a) for a, _ in re.findall(r'(?:in coda|queued): (\d+)/(\d+)', log)]
ahead = [b - 1 for a, b in zip([0] + q, q) if b == a + 1]
kq = int(re.search(r'(?:in coda|queued): \d+/(\d+)', log).group(1))
mq = re.search(r'(?:accodate|enqueued)=(\d+) (?:scartate|dropped)=(\d+) (?:eseguite|served)=(\d+)', log)
enq, dropped, served = map(int, mq.groups())


# ---- modello
def mva(p, A, tau, tau2, resid=True):
    K = (3 * N, N)
    Zc = (Z_BCI + A + EX, Z_PINKY + A + EX)
    Dg = SV + p * tau
    E2 = SV * SV + 2 * p * SV * tau + p * tau2
    res = E2 / (2 * Dg)
    Q = {(0, 0): (0, 0)}; U = {(0, 0): (0, 0)}
    for n in itertools.product(*[range(k + 1) for k in K]):
        if sum(n) == 0:
            continue
        R = [0, 0]; X = [0, 0]; W = [0, 0]
        for c in range(2):
            if n[c] == 0:
                continue
            m = list(n); m[c] -= 1; m = tuple(m)
            qq, uu = Q[m], U[m]
            R[c] = Dg + (sum(Dg * (qq[j] - uu[j]) + uu[j] * res for j in range(2)) if resid else Dg * sum(qq))
            W[c] = sum(qq) - sum(uu)
            X[c] = n[c] / (Zc[c] + R[c])
        Q[n] = tuple(X[c] * R[c] for c in range(2)); U[n] = tuple(X[c] * Dg for c in range(2))
        last = (R, X, W)
    R, X, W = last
    xg = X[0] + X[1]
    us = xg * p * tau
    rtau = tau2 / (2 * tau) if tau else 0.0
    return dict(Rg=(R[0] * X[0] + R[1] * X[1]) / xg + EX, Xg=xg * 1000, U=sum(U[K]), Us=us,
                Uown=us / N, Rp=EX + us / N * rtau, W=(W[0] * X[0] + W[1] * X[1]) / xg)


a = mva(p, A, tm, t2); b = mva(p, A, tm, t2, resid=False)
rtau = t2 / (2 * tm)
Rp_Umis = EX + U_own_mis * rtau
lam = Cg / (T * 1000)
ES = SV + p * tm; ES2 = SV * SV + 2 * p * SV * tm + p * t2
rho = lam * ES
R_mg1 = ES + lam * ES2 / (2 * (1 - rho)) + EX if rho < 1 else None
imp = {}
for delta in (0.05, 0.1, 0.2):
    f = lambda pp: (Z_PAC + mva(pp, A, tm, t2)['Rp']) / (Z_PAC + EX) - 1
    if f(1.0) <= delta:
        imp[delta] = 1.0; continue
    lo, hi = 0.0, 1.0
    for _ in range(40):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if f(mid) <= delta else (lo, mid)
    imp[delta] = lo

out = dict(
    campagna=T_DIR, corsa=d, p=p, N=N, kq=kq, EX=EX, SV=SV, cal_A0=CAL['A0'], cal_Rg0=CAL['Rg0'],
    Cg=Cg, Cp=Cp, enqueued=enq, dropped=dropped, served=served,
    Rg=Rg, Rg_ic=hg, Rp=Rp, Rp_ic=hp, A=A, R_all=(Rg * Cg + Rp * Cp) / (Cg + Cp),
    T=T, Dsum=Dsum, Dmean=Dsum / len(games), conc=conc, Nmean=Nmean,
    z_low=S.median([x for x in z if x < 250]), z_high=S.median([x for x in z if 250 <= x < 320]),
    sess=len(tau), tau=tm, tau_med=S.median(tau), tau2=t2, cv2=t2 / tm ** 2 - 1, rtau=rtau, tau_first=first,
    Utau=sum(tau) / 1000 / T, U_own_mis=U_own_mis,
    Rv=Rv, pe=pe, dist=dist, dist_glob=len(glob), vps=Rv / dist, covm=covm, cov_mis=covm / dist,
    spreco_mis=(sess - covm) / sess, cov_v=cov_v / dist, cov_e=cov_e / dist, cov_ic=1.96 * math.sqrt(var_v) / dist,
    spreco_v=(sess - cov_v) / sess, spreco_e=(sess - cov_e) / sess,
    rip_att=rep[1][1] / sum(rep[1]), rip_non=rep[0][1] / sum(rep[0]),
    Es=p * Rv, ic95=1.96 * math.sqrt(Rv * p * (1 - p)), z=(sess - p * Rv) / math.sqrt(Rv * p * (1 - p)),
    W_mis=S.mean(ahead), W_max=max(ahead), q_max=max(q), B_lb=sum(x >= 1 for x in ahead) / len(ahead), arrivi=len(ahead),
    summ=summ, Xg=Cg / T, Xp=Cp / T, Xt=sess / T,
    U=sum(tau) / 1000 / T + SV * Cg / (T * 1000),
    # P_A come frequenza: quota del flusso lambda (freq) diretta al metodo annotato, cosi'
    # lambda * P_A = lambda_ann. Il rapporto sulle chiamate e 1/invocati restano solo per confronto.
    lam=summ['freq'], lam_ann=summ['freqAnnotati'],
    PA=summ['freqAnnotati'] / summ['freq'],
    Pann_calls=summ['chiamateAnnotati'] / summ['chiamate'], PA_metodi=1 / summ['invocati'],
    q=summ['richieste'] / summ['chiamateAnnotati'],
    lam_invivo=summ['freqAnnotati'] * summ['sessioni'] / summ['chiamateAnnotati'],
    lam_invivo_mod=summ['freq'] * (summ['freqAnnotati'] / summ['freq']) * (summ['richieste'] / summ['chiamateAnnotati']) * p,
    lam_invivo_eff=summ['freq'] * (summ['freqAnnotati'] / summ['freq']) * (summ['richieste'] / summ['chiamateAnnotati']) * pe,
    P_invivo=summ['freqAnnotati'] / summ['freq'] * (summ['richieste'] / summ['chiamateAnnotati']) * p,
    Xg_law=(3 * N / (Z_BCI + A + Rg) + N / (Z_PINKY + A + Rg)) * 1000, Xp_law=N / (Z_PAC + Rp) * 1000,
    little_g=Cg / T * Rg / 1000,
    mva_res=a, mva_exp=b, Rp_Umis=Rp_Umis,
    lam_mg1=lam * 1000, ES=ES, ES2=ES2, rho=rho, R_mg1=R_mg1,
    imp=imp, allung_mis=(Z_PAC + Rp) / (Z_PAC + EX) - 1,
)
json.dump(out, open(os.path.join(HERE, 'risultati_jvm_unica.json'), 'w'), indent=1, default=float)
for k, v in out.items():
    print(k, v)
