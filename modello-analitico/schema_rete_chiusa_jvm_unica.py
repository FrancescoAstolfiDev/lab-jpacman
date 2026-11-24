"""Schema della rete chiusa di Groucho con JVM unica: N partite (pool di N thread) nella stessa JVM,
una sola coda e un solo servente in-vivo condivisi: 4N fantasmi in coda, N Pac-Man diretti in esecuzione.
Scrive fig/schema_rete_chiusa_jvm_unica.png e .svg.
Uso: python3 schema_rete_chiusa_jvm_unica.py   (richiede matplotlib)
"""
import os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle, FancyBboxPatch

HERE = os.path.dirname(os.path.abspath(__file__))
INK, INK2, BLUE, ORANGE, GREEN, RED = '#1f1f1d', '#5f5e58', '#2a78d6', '#eb6834', '#1baf7a', '#c8412b'
plt.rcParams['font.family'] = 'DejaVu Sans'

fig, ax = plt.subplots(figsize=(13.5, 7.6))
ax.set_xlim(0, 17.5); ax.set_ylim(0, 9.8); ax.axis('off')


def arrow(x0, y0, x1, y1, color=INK, lw=1.4):
    ax.annotate('', xy=(x1, y1), xytext=(x0, y0),
                arrowprops=dict(arrowstyle='-|>', color=color, lw=lw, shrinkA=0, shrinkB=0, mutation_scale=14))


def line(xs, ys, color=INK, lw=1.4):
    ax.plot(xs, ys, color=color, lw=lw, solid_capstyle='butt')


def queue(x, y, w=1.3, h=0.8, slots=5, color=INK):
    ax.add_patch(Rectangle((x, y - h / 2), w, h, fill=False, ec=color, lw=1.4))
    for i in range(1, slots):
        ax.plot([x + w * i / slots] * 2, [y - h / 2, y + h / 2], color=color, lw=1)


def server(x, y, label, r=0.45, color=INK, fc='white'):
    ax.add_patch(Circle((x, y), r, fill=True, fc=fc, ec=color, lw=1.4, zorder=3))
    ax.text(x, y, label, ha='center', va='center', fontsize=14, zorder=4)


# ---- una sola JVM
ax.add_patch(Rectangle((0.3, 0.45), 16.9, 9.0, fill=False, ec=INK, lw=1.2))
ax.text(0.5, 9.15, 'JVM unica: N partite eseguite da un pool di N thread, una sola coda e un solo servente in-vivo per tutte',
        fontsize=10.5, weight='bold', va='center')

# ---- centro di ritardo: N partite da 5 thread ciascuna
ax.add_patch(FancyBboxPatch((0.7, 1.55), 4.05, 6.95, boxstyle='round,pad=0.05,rounding_size=0.15', fill=False, ec=GREEN, lw=1.4, ls='--'))
ax.text(2.72, 8.15, 'Thread di gioco', ha='center', fontsize=12, weight='bold', color=GREEN)
ax.text(2.72, 7.78, 'centro di ritardo (∞ serventi)', ha='center', fontsize=9.5, color=INK2)

Y = 5.0
BUS_IN, BUS_OUT = 4.4, 1.0          # x del collettore in uscita, y del ritorno
parts = [('Partita 1', 6.85), ('Partita 2', 5.6), ('Partita N', 3.45)]
names = ['B', 'C', 'I', 'P', 'Pac']
for title, yc in parts:
    ax.add_patch(Rectangle((0.95, yc - 0.55), 3.15, 1.1, fill=True, fc='white', ec=INK2, lw=1))
    ax.text(1.05, yc + 0.35, title, fontsize=9, weight='bold', va='center')
    for i, n in enumerate(names):
        x = 1.3 + i * 0.6
        pac = n == 'Pac'
        ax.add_patch(Circle((x, yc - 0.12), 0.22, fc='#fdebe2' if pac else '#e6f5ee', ec=ORANGE if pac else GREEN, lw=1.1))
        ax.text(x, yc - 0.12, n, ha='center', va='center', fontsize=6.5 if pac else 8)
    # uscita verso il collettore
    line([4.1, BUS_IN], [yc, yc])
ax.text(2.52, 4.55, '⋮', ha='center', va='center', fontsize=20, color=INK2)
line([BUS_IN, BUS_IN], [parts[-1][1], parts[0][1]])
ax.text(2.72, 2.55, '5N thread: 4N fantasmi in coda\n+ N Pac-Man diretti', ha='center', va='center', fontsize=8.5, weight='bold')
ax.text(2.72, 1.98, 'Z: B, C, I = 274,5 ms + A\nP = 224,5 ms + A;  Pac = 100 ms', ha='center', va='center', fontsize=7.6, color=INK2)

# ---- GROUCHO (condiviso)
ax.add_patch(Rectangle((5.2, 1.3), 11.6, 7.2, fill=False, ec=INK, lw=1.4))
ax.text(5.35, 8.2, 'GROUCHO (un solo governance manager per la JVM)', fontsize=10, weight='bold', va='center')
ax.text(5.35, 7.78, r'$\lambda_g$ = X(4N): chiamate dei fantasmi di tutte le N partite (nessun arrivo esterno)', fontsize=9, va='center', color=INK2)

line([BUS_IN, 5.2], [Y, Y]); arrow(5.2, Y, 6.1, Y)
ax.text(4.8, Y + 0.25, r'$\lambda_g$', fontsize=13, ha='center')

# coda condivisa
queue(6.1, Y, w=1.5, slots=6)
ax.text(6.85, Y + 0.65, 'solo i fantasmi', ha='center', fontsize=8.5, color=INK2)
ax.text(6.85, Y - 0.75, 'coda FIFO condivisa', ha='center', fontsize=9.5)
ax.text(6.85, Y - 1.1, 'k posti', ha='center', fontsize=9.5, color=INK2)
# scarti a coda piena
arrow(6.85, Y - 1.35, 6.85, 3.0, color=RED)
ax.text(6.85, 2.95, 'scartate se la coda è piena\n(servono k ≥ 4N − 1)', ha='center', va='top', fontsize=8, color=RED)

# servente in-vivo unico
ax.add_patch(FancyBboxPatch((8.1, 2.25), 5.0, 4.45, boxstyle='round,pad=0.05,rounding_size=0.2', fill=False, ec=BLUE, lw=1.5, ls='--'))
ax.text(10.6, 6.45, 'Servente in-vivo unico', ha='center', fontsize=10, color=BLUE, weight='bold')
ax.text(10.6, 6.15, '(una sessione alla volta per tutte le partite)', ha='center', fontsize=8.5, color=BLUE)
arrow(7.6, Y, 8.6, Y)
server(9.05, Y, r'$\mu_v$')
ax.text(9.05, Y + 0.55, 'valutazione', ha='center', fontsize=9)
ax.text(9.05, Y - 0.75, r'$S_v$', ha='center', fontsize=9, color=INK2)
line([9.5, 12.55], [Y, Y]); arrow(12.55, Y, 13.3, Y)
ax.text(11.25, Y + 0.18, '1 − p', ha='center', fontsize=9.5)
line([9.95, 9.95], [Y, 3.25]); arrow(9.95, 3.25, 10.75, 3.25)
ax.text(10.05, 4.1, 'p', fontsize=11, weight='bold')
server(11.2, 3.25, r'$\mu_t$', color=BLUE, fc='#e8f0fb')
ax.text(11.2, 2.55, 'Invivo: sessione τ', ha='center', fontsize=9.5, weight='bold')
line([11.65, 12.55], [3.25, 3.25]); line([12.55, 12.55], [3.25, Y])
ax.text(10.6, 7.1, r'servizio di un fantasma: $E[S_g] = S_v + p\,E[\tau]$', ha='center', fontsize=9, color=INK2)

# Pac-Man di ogni partita: non entra in coda, va direttamente in esecuzione
PY = 1.72
for _, yc in parts:
    line([4.1, 4.25], [yc - 0.3, yc - 0.3], color=ORANGE)
line([4.25, 4.25], [parts[0][1] - 0.3, PY], color=ORANGE)
line([4.25, 13.9], [PY, PY], color=ORANGE)
arrow(13.9, PY, 13.9, Y - 0.4, color=ORANGE)
ax.text(8.3, PY - 0.22, r'N Pac-Man ($\lambda_{pac}$): non entrano in coda (shouldEvaluate = false)', fontsize=8.5, color=ORANGE, ha='left', va='center')

# esecuzione
queue(13.3, Y, w=1.2, slots=4)
line([14.5, 14.55], [Y, Y])
server(15.0, Y, r'$\mu_e$')
ax.text(14.5, Y + 0.95, 'Esecuzione', ha='center', fontsize=15)
ax.text(15.0, Y - 0.8, 'Level.move', ha='center', fontsize=9, color=INK2)
ax.text(14.1, 2.95, 'Level.move sotto il\nmoveLock della partita:\nbloccata nelle sue\nsessioni τ', ha='left', va='center', fontsize=7.6, color=BLUE)
ax.plot([11.65, 14.05], [3.15, 2.95], color=BLUE, lw=1, ls=':')

# ritorno: ogni thread torna alla propria partita
line([15.45, 16.35], [Y, Y], color=ORANGE, lw=1.8)
line([16.35, 16.35], [Y, BUS_OUT], color=ORANGE, lw=1.8)
line([16.35, 0.5], [BUS_OUT, BUS_OUT], color=ORANGE, lw=1.8)
line([0.5, 0.5], [BUS_OUT, parts[0][1]], color=ORANGE, lw=1.8)
for _, yc in parts:
    arrow(0.5, yc, 0.95, yc, color=ORANGE, lw=1.6)
ax.text(9.0, 0.7, 'ogni thread torna alla propria partita e richiama Level.move: la popolazione resta K = 5N',
        ha='center', fontsize=9.5, color=ORANGE)

os.makedirs(os.path.join(HERE, 'fig'), exist_ok=True)
for ext in ('png', 'svg'):
    fig.savefig(os.path.join(HERE, 'fig', f'schema_rete_chiusa_jvm_unica.{ext}'), dpi=200, bbox_inches='tight', facecolor='white')
print('scritto fig/schema_rete_chiusa_jvm_unica.png e .svg')
