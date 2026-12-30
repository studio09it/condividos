"""Collaudo su Linux: i nomi e i posti di ogni finestra, col tempo che ci vuole a leggerli."""
from base import *
import base


def prova():
    if not LINUX: return
    f = apri_app(); di(f)
    def leggi(nome, dove, x):
        t = time.time(); a = dove.albero(x); q = time.time() - t; dove.ritrai("nomi-" + nome, x)
        di(f"== {nome}: {len(a)} pezzi in {q:.1f}s"); [di("  " * r[0], r[1], repr(r[2])[:70], repr(r[3])[:40], r[5:]) for r in a[:45]]
        esito(f"nomi: {nome}", len(a) > 8 and q < 15, f"{len(a)} in {q:.1f}s")
    leggi("principale", qui, f)
    s = collega(password=None); leggi("sessione", qui, s) if s else di("niente sessione")
    time.sleep(3); di("di là:", base.la.finestre())
    for i, x in enumerate(base.la.finestre()): leggi(f"di-la-{i}", base.la, x)
    qui.foto("nomi-tutto"); base.la.foto("nomi-di-la-tutto")
