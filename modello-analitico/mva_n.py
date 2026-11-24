"""MVA della rete chiusa con JVM UNICA (coda condivisa k = 100, Pac-Man fuori dalla coda) per
N = 1..4 partite in parallelo con p = 0,2. Stesso modello di analisi_jvm_unica.py:
  classi in coda: c=1 Blinky/Clyde/Inky (3N clienti), c=2 Pinky (N clienti)
  domanda D = S_v + p E[tau], ritardo Z_c + A + EX, correzione del servizio residuo
  Pac-Man: R_pac = EX + U_own E[tau^2] / (2 E[tau]), U_own = X_g p E[tau] / N
  tempo di risposta del sistema (tutte le mosse): media di R_g e R_pac pesata sui throughput,
  con X_pac = N / (Z_pac + R_pac).
Ingressi: EX, S_v tarati il 13/11 (risultati_jvm_unica_20261113.json); A, E[tau], E[tau^2] della
corsa N = 4 del 17/11 (risultati_jvm_unica.json).
Scenario "fissi": A e tau restano quelli misurati a N = 4 per ogni N (solo l'effetto della coda).
Scenario "tau(N)": E[tau] scalata con il rapporto tau(N)/tau(4) misurato nella campagna JVM unica
del 13/11 (70,0 / 101,4 / 144,2 / 242,5 ms), CV^2 di tau costante (effetto della CPU sulle sessioni).
Uso: python3 mva_n.py
"""
import itertools, json, os

HERE = os.path.dirname(os.path.abspath(__file__))
CAL = json.load(open(os.path.join(HERE, 'risultati_jvm_unica_20261113.json')))
M4 = json.load(open(os.path.join(HERE, 'risultati_jvm_unica.json')))
EX, SV = CAL['EX'], CAL['SV']
Z_BCI, Z_PINKY, Z_PAC = 274.5, 224.5, 100.0
P = 0.2
A, TAU4, TAU2_4 = M4['A'], M4['tau'], M4['tau2']
CV2 = TAU2_4 / TAU4 ** 2 - 1
TAU_1311 = {1: 70.0, 2: 101.4, 3: 144.2, 4: 242.5}      # TABELLE-20261117.md, JVM unica


def mva(N, p, A, tau, tau2):
    K = (3 * N, N)
    Zc = (Z_BCI + A + EX, Z_PINKY + A + EX)
    Dg = SV + p * tau
    res = (SV * SV + 2 * p * SV * tau + p * tau2) / (2 * Dg)
    Q = {(0, 0): (0.0, 0.0)}; U = {(0, 0): (0.0, 0.0)}
    for n in itertools.product(*[range(k + 1) for k in K]):
        if sum(n) == 0:
            continue
        R = [0.0, 0.0]; X = [0.0, 0.0]
        for c in range(2):
            if n[c] == 0:
                continue
            m = list(n); m[c] -= 1; m = tuple(m)
            R[c] = Dg + sum(Dg * (Q[m][j] - U[m][j]) + U[m][j] * res for j in range(2))
            X[c] = n[c] / (Zc[c] + R[c])
        Q[n] = (X[0] * R[0], X[1] * R[1]); U[n] = (X[0] * Dg, X[1] * Dg)
    xg = X[0] + X[1]
    Rg = (R[0] * X[0] + R[1] * X[1]) / xg + EX
    Us = xg * p * tau
    Rp = EX + Us / N * tau2 / (2 * tau)
    xp = N / (Z_PAC + Rp)
    return dict(Rg=Rg, Rp=Rp, R=(Rg * xg + Rp * xp) / (xg + xp), Xg=xg * 1000, Xp=xp * 1000, U=Us + xg * SV)


righe = []
for N in (1, 2, 3, 4):
    a = mva(N, P, A, TAU4, TAU2_4)
    t = TAU4 * TAU_1311[N] / TAU_1311[4]
    b = mva(N, P, A, t, (1 + CV2) * t * t)
    righe.append(dict(N=N, fissi=a, tauN=dict(tau=t, **b)))

print(f"Ingressi: p={P}  EX={EX:.2f} ms  S_v={SV:.3f} ms  A={A:.1f} ms  E[tau](N=4)={TAU4:.1f} ms  CV2={CV2:.2f}")
print(f"Misurato a N=4 (17/11): R_g={M4['Rg']:.1f}  R_pac={M4['Rp']:.1f}  R={M4['R_all']:.1f} ms\n")
print(f"{'':4}{'--- ingressi fissi (N=4) ---':^40}  {'--- tau(N) scalata come il 13/11 ---':^52}")
print(f"{'N':>3} {'R_g':>9} {'R_pac':>8} {'R':>9} {'U':>6}  {'E[tau]':>8} {'R_g':>9} {'R_pac':>8} {'R':>9} {'U':>6}")
for r in righe:
    a, b = r['fissi'], r['tauN']
    print(f"{r['N']:>3} {a['Rg']:>9.1f} {a['Rp']:>8.1f} {a['R']:>9.1f} {a['U']:>6.3f}  "
          f"{b['tau']:>8.1f} {b['Rg']:>9.1f} {b['Rp']:>8.1f} {b['R']:>9.1f} {b['U']:>6.3f}")
json.dump(righe, open(os.path.join(HERE, 'risultati_mva_n.json'), 'w'), indent=1)
