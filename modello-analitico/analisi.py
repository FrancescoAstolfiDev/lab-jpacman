"""Modello analitico di Groucho (sessione fantasmi, JVM distinte: una JVM, una coda e un servente
in-vivo per partita; alla coda vanno solo i 4 fantasmi, Pac-Man va direttamente in esecuzione) e validazione sui 14 run di tabelle/20261115-203116. Legge data.pkl (prodotto da load.py), scrive risultati.json e fig/*.png.
Uso:  python3 load.py && <python con matplotlib> analisi.py
"""
import os, json, math, pickle, itertools, statistics as S
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
D = pickle.load(open(os.path.join(HERE, 'data.pkl'), 'rb'))

# Tempi di pensiero nominali (jpacman-framework, npc/ghost/*.java e ReplayMoves.java), ms
Z_BCI = 250 + 49 / 2      # Blinky, Clyde, Inky: 250 + U{0..49}
Z_PINKY = 200 + 49 / 2    # Pinky: 200 + U{0..49}
Z_PAC = 100.0             # Pac-Man: sleep fisso tra due mosse
KQ = D[0]['kq'] or 10      # posti della coda (dal log: 'in coda: n/k')
EX = 0.0                  # tempo di esecuzione di Level.move (moveLock), fissato sotto dalla corsa p=1e-4


def measures(r):
    gh = [g for g in r['gh'] if 'lm' in g]
    gc = sum(g['lm'][0] for g in gh); gt = sum(g['lm'][1] for g in gh) / 1e6
    pc = sum(g['lm'][0] for g in r['pac']); pt = sum(g['lm'][1] for g in r['pac']) / 1e6
    nmc = sum(g['nm'][0] for g in gh if 'nm' in g); nmt = sum(g['nm'][1] for g in gh if 'nm' in g) / 1e6
    # Ogni partita ha la propria JVM: i tempi di thread.csv sono relativi alla JVM, quindi il tempo
    # di osservazione del servente in-vivo e' la somma delle durate delle partite (una per JVM).
    tg = sum(b - a for a, b in r['jvmwin']) / 1000
    ms = tg
    tau = r['tau']
    tm = S.mean(tau) if tau else 0.0
    t2 = S.mean(t * t for t in tau) if tau else 0.0
    z = [(g['win'][1] - g['win'][0] - g['run'][1] / 1e6) / (g['run'][0] - 1) for g in r['gh'] if g['run'][0] >= 4]
    zs = sorted(z)
    return dict(gc=gc, pc=pc, Rg=gt / gc, Rp=pt / pc, A=nmt / nmc, Xg_game=gc / tg, tg=tg, makespan=ms,
                tau=tm, tau2=t2, cv2=(t2 / tm ** 2 - 1) if tm else 0.0,
                tau_med=S.median(tau) if tau else 0.0, sess=len(tau),
                Utau=sum(tau) / 1000 / ms, z_med=S.median(z),
                z_low=S.median([x for x in zs if x < 250]), z_high=S.median([x for x in zs if 250 <= x < 320]))


def mva(p, A, Sv, tau, tau2, resid=True):
    """MVA multiclasse esatto sulla rete chiusa di UNA JVM (una partita). Alla stazione in-vivo
    (FIFO, servente singolo) vanno solo i fantasmi: GhostStateGovernanceManager.shouldEvaluate scarta
    Pac-Man prima della coda. Classi: B/C/I (3 clienti) e Pinky (1 cliente); centro di ritardo
    Z + A + EX (EX = esecuzione di Level.move dopo il servizio).
    Pac-Man non e' un cliente della coda, ma la sua mossa prende il moveLock del livello, che la
    sessione tiene per tutta la sua durata: R_pac = EX + U_tau * E[tau^2] / (2 E[tau]).
    Le N partite in parallelo stanno in JVM distinte: N agisce solo sugli ingressi misurati A e tau.
    resid=True: correzione del servizio residuo per tempi di servizio non esponenziali."""
    K = (3, 1)
    Z = (Z_BCI + A + EX, Z_PINKY + A + EX)
    Dm = (Sv + p * tau, Sv + p * tau)
    E2g = Sv * Sv + 2 * p * Sv * tau + p * tau2
    res = (E2g / (2 * Dm[0]), E2g / (2 * Dm[1]))
    Q = {(0, 0): (0, 0)}; U = {(0, 0): (0, 0)}
    for n in itertools.product(*[range(k + 1) for k in K]):
        if sum(n) == 0:
            continue
        R = [0, 0]; X = [0, 0]; W = [0, 0]
        for c in range(2):
            if n[c] == 0:
                continue
            m = list(n); m[c] -= 1; m = tuple(m)
            q, u = Q[m], U[m]
            if resid:
                R[c] = Dm[c] + sum(Dm[j] * (q[j] - u[j]) + u[j] * res[j] for j in range(2))
            else:
                R[c] = Dm[c] * (1 + sum(q))
            W[c] = sum(q) - sum(u)
            X[c] = n[c] / (Z[c] + R[c])
        Q[n] = tuple(X[c] * R[c] for c in range(2)); U[n] = tuple(X[c] * Dm[c] for c in range(2))
        last = (R, X, W)
    R, X, W = last
    xg = X[0] + X[1]
    us = xg * p * tau
    rtau = tau2 / (2 * tau) if tau else 0.0
    return dict(Rg=(R[0] * X[0] + R[1] * X[1]) / xg + EX, Rp=EX + us * rtau, Xg=xg * 1000,
                U=min(1.0, sum(U[K])), Us=us, Wg=(W[0] * X[0] + W[1] * X[1]) / xg, Rtau=rtau)


def mg1(lam, ES, ES2):
    rho = lam * ES
    if rho >= 1:
        return rho, None
    return rho, ES + lam * ES2 / (2 * (1 - rho))


M = [measures(r) for r in D]

# Esecuzione di Level.move: R di Pac-Man nella corsa p=1e-4 (nessuna coda, nessuna sessione da attendere)
r0, m0 = D[0], M[0]
EX = m0['Rp']
# Calibrazione di Sv (unico parametro non misurabile direttamente) sulla stessa corsa
lo, hi = 0.01, 50.0
for _ in range(60):
    mid = (lo + hi) / 2
    if mva(r0['p'], m0['A'], mid, 0, 0)['Rg'] < m0['Rg']:
        lo = mid
    else:
        hi = mid
SV = (lo + hi) / 2

rows = []
for r, m in zip(D, M):
    p, N = r['p'], r['N']
    R = 0; sess = 0; dist = 0; covm = 0; cov_v = 0; cov_e = 0; var_v = 0; ep = 0
    rep = [[0, 0], [0, 0]]
    seqs = r['states']
    for seq in seqs.values():
        R += len(seq); sess += sum(a == 'true' for a, _ in seq)
    pe = sess / R
    glob = set()
    for seq in seqs.values():
        st = [s for _, s in seq]; c = Counter(st); dist += len(c); glob.update(st)
        covm += len({s for a, s in seq if a == 'true'})
        runs = Counter(st[i] for i in range(len(st)) if i == 0 or st[i] != st[i - 1]); ep += sum(runs.values())
        for n in c.values():
            qn = (1 - pe) ** n; cov_v += 1 - qn; var_v += qn * (1 - qn)
        cov_e += sum(1 - (1 - pe) ** n for n in runs.values())
        for i in range(len(seq) - 1):
            rep[seq[i][0] == 'true'][seq[i + 1][1] == seq[i][1]] += 1
    cov_p_nominal = 0
    for seq in seqs.values():
        c = Counter(s for _, s in seq)
        cov_p_nominal += sum(1 - (1 - p) ** n for n in c.values())
    Es = p * R; sd = math.sqrt(R * p * (1 - p))
    a = mva(p, m['A'], SV, m['tau'], m['tau2'])
    b = mva(p, m['A'], SV, m['tau'], m['tau2'], resid=False)
    # M/G/1 aperto con il tasso di arrivo dei fantasmi misurato in ciascuna JVM (= una partita)
    calls = m['gc']
    lam = calls / (m['makespan'] * 1000)  # 1/ms
    ES = SV + p * m['tau']
    ES2 = SV * SV + 2 * p * SV * m['tau'] + p * m['tau2']
    rho, Rmg1 = mg1(lam, ES, ES2)
    if Rmg1 is not None:
        Rmg1 += EX
    rtau = m['tau2'] / (2 * m['tau']) if m['tau'] else 0.0
    ahead = [q[i] - 1 for q in r['qseq'] for i in range(1, len(q)) if q[i] == q[i - 1] + 1]
    s = r['summ']
    rows.append(dict(
        p=p, N=N, richieste=R, chiamateAnn=calls, sessioni=sess, attese=Es, ic95=1.96 * sd,
        z=(sess - Es) / sd if sd else 0.0, p_eff=pe,
        distinti=dist, distinti_glob=len(glob), episodi=ep, visite_per_stato=R / dist,
        cov_mis=covm / dist, cov_nom=cov_p_nominal / dist, cov_vis=cov_v / dist, cov_ep=cov_e / dist,
        cov_ic=1.96 * math.sqrt(var_v) / dist,
        spreco_mis=(sess - covm) / sess if sess else 0.0, spreco_vis=(sess - cov_v) / sess if sess else 0.0,
        spreco_ep=(sess - cov_e) / sess if sess else 0.0,
        rip_att=rep[1][1] / sum(rep[1]) if sum(rep[1]) else None, rip_non=rep[0][1] / sum(rep[0]) if sum(rep[0]) else None,
        z_med=m['z_med'], z_low=m['z_low'], z_high=m['z_high'], A=m['A'], tau=m['tau'], tau_med=m['tau_med'], cv2=m['cv2'],
        Rg_mis=m['Rg'], Rp_mis=m['Rp'], Rg_exp=b['Rg'], Rg_res=a['Rg'], Rp_exp=b['Rp'], Rp_res=a['Rp'], Rp_Umis=EX + m['Utau'] * rtau, Rtau=rtau, chiamatePac=m['pc'],
        X_mis=m['Xg_game'], X_exp=b['Xg'], X_res=a['Xg'],
        Us_mis=m['Utau'], Us_exp=b['Us'], Us_res=a['Us'], U_res=a['U'], U_exp=b['U'],
        Uv_mis=m['Utau'] + SV * calls / (m['makespan'] * 1000),
        W_mis=S.mean(ahead) if ahead else 0.0, W_exp=b['Wg'], W_res=a['Wg'], Pocc_lb=sum(x >= 1 for x in ahead) / len(ahead) if ahead else 0.0, W_max=max(ahead) if ahead else 0,
        scarti=r['drop'], p_scarto=r['drop'] / calls,
        rho_mg1=rho, R_mg1=Rmg1, R_all_mis=m['Rg'],
        lam_s=calls / m['makespan'],
        lam_metodi=s['freq'], lam_ann=s['freqAnnotati'], P_ann_calls=s['chiamateAnnotati'] / s['chiamate'],
        q=s['richieste'] / s['chiamateAnnotati'], ch_ann=s['chiamateAnnotati'], ch_tot=s['chiamate'], invocati=s['invocati'],
        lam_invivo_tab=s['freqAnnotati'] * s['sessioni'] / s['chiamateAnnotati'],
        lam_invivo_dec=s['freqAnnotati'] * (s['richieste'] / s['chiamateAnnotati']) * pe,
        sess_rate_jvm=sess / m['makespan'], tempo_metodo_us=s['tempoMetodoUs'],
        makespan=m['makespan'], Tgioco=m['tg'] / 50,
        tau_first=S.mean(r['tau_first']) if r['tau_first'] else None, n_first=len(r['tau_first']),
        tau_next=S.mean(r['tau_next']) if r['tau_next'] else None, n_next=len(r['tau_next']),
    ))

json.dump(dict(Sv=SV, EX=EX, KQ=KQ, dati='tabelle/20261115-203116', Z=dict(BCI=Z_BCI, Pinky=Z_PINKY, Pac=Z_PAC), rows=rows),
          open(os.path.join(HERE, 'risultati.json'), 'w'), indent=1)
print('EX = %.3f ms, Sv calibrato = %.3f ms' % (EX, SV))

# ------------------------------------------------------------------ figure
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

INK, INK2, GRID = '#1f1f1d', '#5f5e58', '#e4e3de'
C1, C2, C3 = '#2a78d6', '#eb6834', '#1baf7a'
plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 10, 'axes.edgecolor': INK2,
                     'axes.labelcolor': INK, 'xtick.color': INK2, 'ytick.color': INK2,
                     'axes.spines.top': False, 'axes.spines.right': False, 'axes.grid': True,
                     'grid.color': GRID, 'grid.linewidth': 0.8, 'lines.linewidth': 2,
                     'legend.frameon': False, 'figure.dpi': 200})
FIG = os.path.join(HERE, 'fig'); os.makedirs(FIG, exist_ok=True)
P = [x for x in rows if x['N'] == 4]
NN = sorted([x for x in rows if x['p'] == 0.2], key=lambda x: x['N'])
ps = [x['p'] for x in P]


def save(fig, name):
    fig.tight_layout(); fig.savefig(os.path.join(FIG, name), facecolor='white'); plt.close(fig)


# 1. sessioni misurate / attese
fig, ax = plt.subplots(figsize=(6.4, 3.4))
ax.plot(ps, [x['sessioni'] / x['richieste'] / x['p'] for x in P], 'o', color=INK, ms=6, label='misurato', zorder=3)
ax.errorbar(ps, [1] * len(ps), yerr=[x['ic95'] / x['attese'] if x['attese'] else 0 for x in P], fmt='none', ecolor=C1, elinewidth=2, capsize=4, label='Binomiale: IC 95%')
ax.axhline(1, color=C1, lw=1)
ax.set_xscale('log'); ax.set_ylim(0, 2.2); ax.set_xlabel('probabilità di attivazione p'); ax.set_ylabel('sessioni / (p · richieste)')
ax.legend(loc='upper right'); save(fig, 'f1_attivazione.png')

# 2. copertura
fig, ax = plt.subplots(figsize=(6.4, 3.6))
ax.plot(ps, [x['cov_vis'] for x in P], '-', color=C1, label='modello per visita (limite sup.)')
ax.plot(ps, [x['cov_ep'] for x in P], '--', color=C2, label='modello per episodio (limite inf.)')
ax.plot(ps, [x['cov_mis'] for x in P], 'o', color=INK, ms=6, label='misurato', zorder=3)
ax.set_xlabel('probabilità di attivazione p'); ax.set_ylabel('copertura degli stati'); ax.set_ylim(0, 1.02)
ax.legend(loc='lower right'); save(fig, 'f2_copertura.png')

# 3. tempo di risposta vs p
fig, ax = plt.subplots(figsize=(6.4, 3.6))
ax.plot(ps, [x['Rg_exp'] for x in P], '--', color=C2, label='MVA esponenziale')
ax.plot(ps, [x['Rg_res'] for x in P], '-', color=C1, label='MVA con residuo')
ax.plot(ps, [x['Rg_mis'] for x in P], 'o', color=INK, ms=6, label='misurato', zorder=3)
ax.set_xscale('log'); ax.set_yscale('log'); ax.set_xlabel('probabilità di attivazione p'); ax.set_ylabel('R fantasmi: Level.move (ms)')
ax.legend(loc='upper left'); save(fig, 'f3_risposta_p.png')

# 4. tempo di risposta vs N
fig, ax = plt.subplots(figsize=(6.4, 3.4))
ns = [x['N'] for x in NN]
ax.plot(ns, [x['Rg_exp'] for x in NN], '--', color=C2, label='MVA esponenziale')
ax.plot(ns, [x['Rg_res'] for x in NN], '-', color=C1, label='MVA con residuo')
ax.plot(ns, [x['Rg_mis'] for x in NN], 'o', color=INK, ms=6, label='misurato', zorder=3)
ax.set_xticks(ns); ax.set_xlabel('partite in parallelo N (p = 0.2)'); ax.set_ylabel('R fantasmi (ms)')
ax.legend(loc='upper left'); save(fig, 'f4_risposta_N.png')

# 5. throughput per partita
fig, ax = plt.subplots(figsize=(6.4, 3.4))
ax.plot(ps, [x['X_exp'] for x in P], '--', color=C2, label='MVA esponenziale')
ax.plot(ps, [x['X_res'] for x in P], '-', color=C1, label='MVA con residuo')
ax.plot(ps, [x['X_mis'] for x in P], 'o', color=INK, ms=6, label='misurato', zorder=3)
ax.set_xscale('log'); ax.set_ylim(0, None); ax.set_xlabel('probabilità di attivazione p'); ax.set_ylabel('richieste fantasmi / s per partita')
ax.legend(loc='lower left'); save(fig, 'f5_throughput.png')

# 6. utilizzazione da sessioni
fig, ax = plt.subplots(figsize=(6.4, 3.4))
ax.plot(ps, [x['Us_res'] for x in P], '-', color=C1, label='MVA con residuo')
ax.plot(ps, [x['Us_mis'] for x in P], 'o', color=INK, ms=6, label='misurato: Σ τ / durata', zorder=3)
ax.set_xscale('log'); ax.set_ylim(0, None); ax.set_xlabel('probabilità di attivazione p'); ax.set_ylabel('utilizzazione da sessioni in-vivo')
ax.legend(loc='upper left'); save(fig, 'f6_utilizzazione.png')
# 7. tempo di risposta di Pac-Man (attesa del moveLock)
fig, ax = plt.subplots(figsize=(6.4, 3.4))
ax.plot(ps, [x['Rp_res'] for x in P], '-', color=C1, label='formula con U_τ della MVA')
ax.plot(ps, [x['Rp_Umis'] for x in P], '--', color=C3, label='formula con U_τ misurata')
ax.plot(ps, [x['Rp_mis'] for x in P], 'o', color=INK, ms=6, label='misurato', zorder=3)
ax.set_xscale('log'); ax.set_ylim(0, None); ax.set_xlabel('probabilità di attivazione p'); ax.set_ylabel('R Pac-Man: Level.move (ms)')
ax.legend(loc='upper left'); save(fig, 'f7_pacman.png')
print('figure in', FIG)

# ------------------------------------------------- vincolo di impercettibilità (O1)
def pmax(N, ref, resid, delta):
    t2 = ref['tau'] ** 2 * (1 + ref['cv2'])
    base = mva(0, ref['A'], SV, ref['tau'], t2, resid)['Rp']
    lo, hi = 0.0, 1.0
    for _ in range(50):
        mid = (lo + hi) / 2
        rp = mva(mid, ref['A'], SV, ref['tau'], t2, resid)['Rp']
        lo, hi = (mid, hi) if (Z_PAC + rp) / (Z_PAC + base) - 1 <= delta else (lo, mid)
    return lo
imp = []
for x in NN:
    for delta in (0.05, 0.10, 0.20):
        imp.append(dict(N=x['N'], delta=delta, p_res=pmax(x['N'], x, True, delta), p_exp=pmax(x['N'], x, False, delta)))
out = json.load(open(os.path.join(HERE, 'risultati.json')))
out['impercettibilita'] = imp
json.dump(out, open(os.path.join(HERE, 'risultati.json'), 'w'), indent=1)
for i in imp: print(i)
