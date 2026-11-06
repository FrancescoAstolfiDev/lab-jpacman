#!/usr/bin/env python3
"""Genera mosse/set50: 50 elenchi di mosse molto diversi tra loro, sempre uguali a ogni generazione.

Ogni famiglia esercita il gioco in modo diverso. Un candidato viene scartato se le sue coppie (tile,
direzione) coincidono troppo con quelle di un file gia' accettato (indice di Jaccard > SOGLIA).
"""
import csv
import itertools
import os
import random
import sys
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
BOARD = os.path.join(HERE, "..", "..", "jpacman-framework", "src", "main", "resources", "board.txt")
OUT = os.path.join(HERE, "set50")
SEED = 20261104
SOGLIA = 0.6
MAX_MOSSE = 300
DIRS = {"NORTH": (0, -1), "SOUTH": (0, 1), "WEST": (-1, 0), "EAST": (1, 0)}
OPPOSTA = {"NORTH": "SOUTH", "SOUTH": "NORTH", "WEST": "EAST", "EAST": "WEST"}

rows = open(BOARD).read().split("\n")
rows = [r for r in rows if r]
H, W = len(rows), len(rows[0])
START = next((x, y) for y, r in enumerate(rows) for x, c in enumerate(r) if c == "P")


def libero(p):
    return rows[p[1]][p[0]] != "#"


def vicino(p, d):
    return (p[0] + DIRS[d][0]) % W, (p[1] + DIRS[d][1]) % H


def raggiungibili():
    visti, coda = {START}, deque([START])
    while coda:
        p = coda.popleft()
        for d in DIRS:
            n = vicino(p, d)
            if libero(n) and n not in visti:
                visti.add(n)
                coda.append(n)
    return visti


TILE = sorted(raggiungibili())
PUNTINI = {p for p in TILE if rows[p[1]][p[0]] == "."}


def percorso(da, a, rng):
    """Percorso minimo; a parita' di lunghezza sceglie a caso, cosi' i file non coincidono."""
    ordine = list(DIRS)
    rng.shuffle(ordine)
    prec, coda = {da: None}, deque([da])
    while coda:
        p = coda.popleft()
        if p == a:
            break
        for d in ordine:
            n = vicino(p, d)
            if libero(n) and n not in prec:
                prec[n] = (p, d)
                coda.append(n)
    mosse = []
    p = a
    while prec[p] is not None:
        p, d = prec[p]
        mosse.append(d)
    return mosse[::-1]


class Partita:
    def __init__(self):
        self.pos, self.mosse = START, []

    def muovi(self, d):
        self.mosse.append(d)
        n = vicino(self.pos, d)
        if libero(n):
            self.pos = n

    def vai(self, a, rng):
        for d in percorso(self.pos, a, rng):
            self.muovi(d)

    def muri_accanto(self):
        return [d for d in DIRS if not libero(vicino(self.pos, d))]

    def liberi_accanto(self):
        return [d for d in DIRS if libero(vicino(self.pos, d))]


def copertura(rng, _):
    """Mangia tutti i puntini partendo da un'area a caso: la partita si chiude con una vittoria."""
    g = Partita()
    resto = set(PUNTINI)
    cx, cy = rng.randrange(W), rng.randrange(H)
    while resto:
        vicini = sorted(resto, key=lambda p: (abs(p[0] - cx) + abs(p[1] - cy), rng.random()))
        g.vai(vicini[0], rng)
        cx, cy = g.pos
        if rng.random() < 0.15:
            cx, cy = rng.randrange(W), rng.randrange(H)
        resto -= visitati(g)
    return g


def visitati(g):
    p, viste = START, {START}
    for d in g.mosse:
        n = vicino(p, d)
        if libero(n):
            p = n
        viste.add(p)
    return viste


def regione(rng, i):
    """Raggiunge una delle 9 zone della griglia e resta a girarci dentro."""
    zx, zy = i % 3, (i // 3) % 3
    zona = [p for p in TILE if p[0] * 3 // W == zx and p[1] * 3 // H == zy]
    g = Partita()
    lunghezza = rng.randint(60, 220)
    while len(g.mosse) < lunghezza:
        g.vai(rng.choice(zona), rng)
    return g


def casuale(rng, _):
    """Passeggiata casuale senza tornare subito indietro, se non in un vicolo cieco."""
    g = Partita()
    ultima = None
    for _ in range(rng.randint(60, MAX_MOSSE)):
        scelte = [d for d in g.liberi_accanto() if d != (OPPOSTA[ultima] if ultima else None)]
        ultima = rng.choice(scelte or g.liberi_accanto())
        g.muovi(ultima)
    return g


def tunnel(rng, _):
    """Attraversa piu' volte il tunnel della riga 9, facendo un giro diverso tra un passaggio e l'altro."""
    g = Partita()
    riga = next(y for y in range(H) if libero((0, y)) and (0, y) in TILE)
    lato = rng.choice(["WEST", "EAST"])
    for _ in range(rng.randint(3, 7)):
        ingresso = (0, riga) if lato == "WEST" else (W - 1, riga)
        g.vai(ingresso, rng)
        g.muovi(lato)
        for _ in range(rng.randint(1, 3)):
            g.vai(rng.choice(TILE), rng)
        lato = rng.choice(["WEST", "EAST"])
    return g


def muri(rng, _):
    """Si ferma in punti diversi: va contro i muri e oscilla tra due tile."""
    g = Partita()
    for _ in range(rng.randint(4, 8)):
        g.vai(rng.choice(TILE), rng)
        for _ in range(rng.randint(3, 10)):
            contro = g.muri_accanto()
            if contro and rng.random() < 0.6:
                g.muovi(rng.choice(contro))
            else:
                d = rng.choice(g.liberi_accanto())
                g.muovi(d)
                g.muovi(OPPOSTA[d])
    return g


def fermo(rng, _):
    """Raggiunge un tile e poi non si sposta piu': va solo contro i muri."""
    g = Partita()
    con_muri = [p for p in TILE if any(not libero(vicino(p, d)) for d in DIRS)]
    g.vai(rng.choice(con_muri), rng)
    contro = g.muri_accanto()
    for _ in range(rng.randint(40, 150)):
        g.muovi(rng.choice(contro))
    return g


def giro(rng, i):
    """Visita i quattro angoli della griglia in un ordine diverso per ogni file."""
    angoli = [min(TILE, key=lambda p: abs(p[0] - cx) + abs(p[1] - cy))
              for cx, cy in [(0, 0), (W - 1, 0), (0, H - 1), (W - 1, H - 1)]]
    ordini = list(itertools.permutations(angoli))
    g = Partita()
    for angolo in ordini[(i * 5) % len(ordini)]:
        g.vai(angolo, rng)
    return g


FAMIGLIE = [("copertura", copertura, 6), ("regione", regione, 9), ("casuale", casuale, 10),
            ("tunnel", tunnel, 6), ("muri", muri, 6), ("fermo", fermo, 5), ("giro", giro, 8)]


def impronta(mosse):
    p, viste = START, set()
    for d in mosse:
        viste.add((p, d))
        n = vicino(p, d)
        if libero(n):
            p = n
    return viste


def jaccard(a, b):
    return len(a & b) / len(a | b)


def compatta(mosse):
    return [(d, sum(1 for _ in g)) for d, g in itertools.groupby(mosse)]


def main():
    rng = random.Random(SEED)
    os.makedirs(OUT, exist_ok=True)
    accettati = []
    numero = 0
    for nome, genera, quanti in FAMIGLIE:
        fatti = 0
        for tentativo in range(5000):
            if fatti == quanti:
                break
            mosse = genera(rng, fatti + tentativo)
            mosse = mosse.mosse[:MAX_MOSSE] if nome != "copertura" else mosse.mosse
            f = impronta(mosse)
            if any(jaccard(f, a["impronta"]) > SOGLIA for a in accettati):
                continue
            numero += 1
            fatti += 1
            accettati.append({"id": "m%02d" % numero, "famiglia": nome, "mosse": mosse, "impronta": f})
        if fatti < quanti:
            sys.exit("famiglia %s: solo %d file su %d con soglia %s" % (nome, fatti, quanti, SOGLIA))

    for vecchio in os.listdir(OUT):
        os.remove(os.path.join(OUT, vecchio))
    with open(os.path.join(OUT, "indice.csv"), "w", newline="") as out:
        righe = csv.writer(out)
        righe.writerow(["id", "file", "famiglia", "mosse", "tile_visitati", "puntini_coperti"])
        for a in accettati:
            nome = "%s-%s.txt" % (a["id"], a["famiglia"])
            with open(os.path.join(OUT, nome), "w") as f:
                f.write("# %s, famiglia %s. Generato da genera-set50.py\n" % (a["id"], a["famiglia"]))
                for d, n in compatta(a["mosse"]):
                    f.write("%s %d\n" % (d, n))
            g = Partita()
            g.mosse = a["mosse"]
            viste = visitati(g)
            righe.writerow([a["id"], nome, a["famiglia"], len(a["mosse"]), len(viste), len(viste & PUNTINI)])

    coppie = [jaccard(a["impronta"], b["impronta"]) for a, b in itertools.combinations(accettati, 2)]
    print("file=%d mosse_tot=%d jaccard_medio=%.3f jaccard_max=%.3f" % (
        len(accettati), sum(len(a["mosse"]) for a in accettati), sum(coppie) / len(coppie), max(coppie)))


if __name__ == "__main__":
    main()
