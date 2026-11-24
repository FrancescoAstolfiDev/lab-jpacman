"""Schema della rete chiusa di Groucho (sessione fantasmi, JVM distinte).
Scrive fig/schema_rete_chiusa.png e fig/schema_rete_chiusa.svg.
Uso: python3 schema_rete_chiusa.py   (richiede matplotlib)
"""
import os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle, FancyBboxPatch

HERE = os.path.dirname(os.path.abspath(__file__))
INK, INK2, BLUE, ORANGE, GREEN = '#1f1f1d', '#5f5e58', '#2a78d6', '#eb6834', '#1baf7a'

fig, ax = plt.subplots(figsize=(13, 7.2))
ax.set_xlim(0, 17); ax.set_ylim(0, 9.4); ax.axis('off')
plt.rcParams['font.family'] = 'DejaVu Sans'


def arrow(x0, y0, x1, y1, color=INK, lw=1.4, head=True):
    ax.annotate('', xy=(x1, y1), xytext=(x0, y0),
                arrowprops=dict(arrowstyle='-|>' if head else '-', color=color, lw=lw,
                                shrinkA=0, shrinkB=0, mutation_scale=14))


def line(xs, ys, color=INK, lw=1.4):
    ax.plot(xs, ys, color=color, lw=lw, solid_capstyle='butt')


def queue(x, y, w=1.3, h=0.8, slots=5, color=INK):
    ax.add_patch(Rectangle((x, y - h / 2), w, h, fill=False, ec=color, lw=1.4))
    for i in range(1, slots):
        ax.plot([x + w * i / slots] * 2, [y - h / 2, y + h / 2], color=color, lw=1)


def server(x, y, label, r=0.45, color=INK, fc='white'):
    ax.add_patch(Circle((x, y), r, fill=True, fc=fc, ec=color, lw=1.4, zorder=3))
    ax.text(x, y, label, ha='center', va='center', fontsize=14, zorder=4)


# ---- copie delle JVM (una per partita, fino a N insieme)
for k in (2, 1):
    ax.add_patch(Rectangle((0.35 + 0.12 * k, 0.55 - 0.12 * k), 16.2, 8.45, fill=True, fc='#f4f4f1', ec=INK2, lw=0.8, zorder=0))
ax.add_patch(Rectangle((0.35, 0.55), 16.2, 8.45, fill=True, fc='white', ec=INK, lw=1.2, zorder=0.5))
ax.text(0.55, 8.7, 'JVM di una partita  (N JVM in parallelo, una per partita: nessuna coda condivisa)', fontsize=10.5, weight='bold', va='center')

# ---- centro di ritardo: thread di gioco (popolazione fissa K = 5)
ax.add_patch(FancyBboxPatch((0.75, 2.2), 3.3, 5.5, boxstyle='round,pad=0.05,rounding_size=0.15', fill=False, ec=GREEN, lw=1.4, ls='--'))
ax.text(2.4, 7.35, 'Thread di gioco', ha='center', fontsize=12, weight='bold', color=GREEN)
ax.text(2.4, 6.95, 'centro di ritardo (∞ serventi)', ha='center', fontsize=9.5, color=INK2)
cls = [('Blinky', 'Z = 274,5 ms + A'), ('Clyde', 'Z = 274,5 ms + A'), ('Inky', 'Z = 274,5 ms + A'),
       ('Pinky', 'Z = 224,5 ms + A'), ('Pac-Man', 'Z = 100 ms')]
ys = [6.4, 5.65, 4.9, 4.15, 3.4]
for (n, z), y in zip(cls, ys):
    ax.add_patch(Circle((1.25, y), 0.28, fc='#e6f5ee' if n != 'Pac-Man' else '#fdebe2', ec=GREEN if n != 'Pac-Man' else ORANGE, lw=1.2))
    ax.text(1.68, y + 0.1, n, fontsize=9.5, va='center', weight='bold')
    ax.text(1.68, y - 0.17, z, fontsize=8.5, va='center', color=INK2)
ax.text(2.4, 2.6, 'K = 5 thread: 4 fantasmi\nin coda + Pac-Man', ha='center', va='center', fontsize=9.5, weight='bold')

# ---- GROUCHO
ax.add_patch(Rectangle((5.0, 1.3), 11.2, 6.7, fill=False, ec=INK, lw=1.4))
ax.text(5.15, 7.7, 'GROUCHO', fontsize=10, weight='bold', va='center')
ax.text(5.15, 7.25, r'$\lambda_g$ = X(4): chiamate dei fantasmi a Level.move, determinate dalla popolazione (nessun arrivo esterno)', fontsize=9, va='center', color=INK2)

Y = 5.0
# uscita dai thread verso Groucho
line([4.05, 5.0], [Y, Y]); arrow(5.0, Y, 5.9, Y)
ax.text(4.5, Y + 0.25, r'$\lambda_g$', fontsize=13, ha='center')

# coda del governance manager
queue(5.9, Y, w=1.4)
ax.text(6.6, Y - 0.75, 'coda FIFO', ha='center', fontsize=9.5)
ax.text(6.6, Y - 1.1, 'k = 10 posti', ha='center', fontsize=9.5, color=INK2)
ax.text(6.6, Y + 0.65, 'solo i fantasmi', ha='center', fontsize=8.5, color=INK2)

# servente in-vivo unico: valutazione + (con prob. p) sessione
ax.add_patch(FancyBboxPatch((7.75, 2.25), 5.0, 4.15, boxstyle='round,pad=0.05,rounding_size=0.2', fill=False, ec=BLUE, lw=1.5, ls='--'))
ax.text(10.25, 6.15, 'Servente in-vivo unico', ha='center', fontsize=10, color=BLUE, weight='bold')
ax.text(10.25, 5.87, '(una richiesta alla volta)', ha='center', fontsize=8.5, color=BLUE)
arrow(7.3, Y, 8.25, Y)
server(8.7, Y, r'$\mu_v$')
ax.text(8.7, Y + 0.55, 'valutazione', ha='center', fontsize=9)
ax.text(8.7, Y - 0.75, r'$S_v \approx 0{,}7$ ms', ha='center', fontsize=8.5, color=INK2)
# ramo 1-p (diretto)
line([9.15, 12.2], [Y, Y]); arrow(12.2, Y, 12.95, Y)
ax.text(10.9, Y + 0.18, '1 − p', ha='center', fontsize=9.5)
# ramo p (sessione)
line([9.6, 9.6], [Y, 3.25]); arrow(9.6, 3.25, 10.4, 3.25)
ax.text(9.7, 4.1, 'p', fontsize=11, weight='bold')
server(10.85, 3.25, r'$\mu_t$', color=BLUE, fc='#e8f0fb')
ax.text(10.85, 2.55, 'Invivo: sessione τ', ha='center', fontsize=9.5, weight='bold')
line([11.3, 12.2], [3.25, 3.25]); line([12.2, 12.2], [3.25, Y]);
ax.text(10.25, 6.75, r'servizio di un fantasma: $E[S_g] = S_v + p\,E[\tau]$', ha='center', fontsize=9, color=INK2)

# Pac-Man: non entra in coda, va direttamente in esecuzione
PY = 1.95
line([4.05, 4.6], [3.4, 3.4], color=ORANGE); line([4.6, 4.6], [3.4, PY], color=ORANGE)
line([4.6, 13.55], [PY, PY], color=ORANGE)
arrow(13.55, PY, 13.55, Y - 0.4, color=ORANGE)
ax.text(7.0, PY - 0.35, r'Pac-Man ($\lambda_{pac}$): non entra in coda (shouldEvaluate = false)', fontsize=8.5, color=ORANGE, ha='left')

# esecuzione
queue(12.95, Y, w=1.2, slots=4)
line([14.15, 14.2], [Y, Y])
server(14.65, Y, r'$\mu_e$')
ax.text(14.15, Y + 0.95, 'Esecuzione', ha='center', fontsize=15)
ax.text(14.65, Y - 0.8, 'Level.move', ha='center', fontsize=9, color=INK2)
ax.text(13.75, 2.95, 'Level.move sotto\nil moveLock: bloccata\nin ogni sessione τ', ha='left', va='center', fontsize=7.6, color=BLUE)
ax.plot([11.3, 13.7], [3.15, 2.95], color=BLUE, lw=1, ls=':')

# ritorno ai thread (chiusura della rete)
line([15.1, 15.8], [Y, Y], color=ORANGE, lw=1.8)
line([15.8, 15.8], [Y, 1.05], color=ORANGE, lw=1.8)
line([15.8, 2.4], [1.05, 1.05], color=ORANGE, lw=1.8)
arrow(2.4, 1.05, 2.4, 2.15, color=ORANGE, lw=1.8)
ax.text(9.1, 0.75, 'il thread torna a "pensare" (schedule / sleep) e poi richiama Level.move: la popolazione resta K = 5',
        ha='center', fontsize=9.5, color=ORANGE)

os.makedirs(os.path.join(HERE, 'fig'), exist_ok=True)
for ext in ('png', 'svg'):
    fig.savefig(os.path.join(HERE, 'fig', f'schema_rete_chiusa.{ext}'), dpi=200, bbox_inches='tight', facecolor='white')
print('scritto fig/schema_rete_chiusa.png e .svg')
