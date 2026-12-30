"""Solo Mac: quanto ci mette una finestra ad andare a schermo intero e a tornare. Gira uguale con l'app nuova e con quella del sito (origine nightly): si confrontano i tempi.
Il 30/12/2026, su due giri, il collegamento era rimasto a metà: la finestra era già grande quanto lo schermo, ma sullo schermo si vedeva ancora quella piccola."""
from base import *
import mani
from tappe_mac import ora, posto, piena, vicino


def verde(f):
    """Il pulsante verde, premuto da fuori: vale anche a schermo intero, dove non si vede."""
    b = mani._ax(mani._finestra(f), "AXFullScreenButton")
    if b is None or mani.AS.AXUIElementPerformAction(b, "AXPress"): di("   il pulsante verde non risponde")


def finestra(f):
    """Se è di nuovo una finestra. Non sempre nel posto di prima: il 30/12/2026, su un Mac Apple Silicon di GitHub, ne cambiava uno anche TextEdit."""
    return ora(f) and not piena(f) and not mani._ax(mani._finestra(f), "AXFullScreen")


def giro(cosa, f, premi):
    prima = posto(ora(f)); tempi = []
    for va, fatto in ((True, lambda: piena(f)), (False, lambda: finestra(f))):
        t = time.time(); premi(); bene = aspetta(fatto, 60, .1); s = time.time() - t; tempi.append(round(s, 1) if bene else None)
        if not bene:
            di("   ferma a metà, verso", "lo schermo intero" if va else "la finestra", "| si vedono:", [(x["id"], posto(x)) for x in qui.finestre()], "| per macOS è intera:", mani._ax(mani._finestra(f), "AXFullScreen")); qui.foto(f"intero-meta-{cosa}-{len(esiti)}")
            if not ora(f): aspetta(lambda: ora(f), 60, .5); di("   ricompare dopo altri", round(time.time() - t - s, 1), "secondi", posto(ora(f)))
        elif not va and not vicino(ora(f), prima, 6): di("   torna, ma in un altro posto:", prima, posto(ora(f)))
        time.sleep(2)
    return tempi


def giri(n, *a):
    """Fino a [n] giri: al primo che non riesce ci si ferma, dice già tutto e costa due minuti."""
    r = []
    while len(r) < n and None not in sum(r, []): r.append(giro(*a))
    return r


def prova():
    if not MAC: return di("   solo sul Mac")
    f = apri_app(theme="dark", **{"first-run-done": "Y"}); qui.davanti(f)
    r = giri(3, "principale", f, lambda: verde(f)); esito("intero: la principale va e torna sempre, col pulsante verde", all(x is not None for t in r for x in t), r)
    qui.muovi(5, 500); s = collega(); time.sleep(5)
    if not s: return esito("intero: il collegamento si apre", False)
    qui.misura(s, 40, 86, 1280, 720); qui.davanti(s); qui.muovi(5, 500)
    r = giri(6, "collegamento", s, lambda: verde(s)); esito("intero: il collegamento va e torna sempre, col pulsante verde", all(x is not None for t in r for x in t), r)
    if not ora(s): return
    if qui.trova(s, "Mostra i comandi"): qui.premi(s, "Mostra i comandi")
    qui.premi(s, "Guarda"); qui.premi(s, "Tieni aperta la barra"); qui.muovi(5, 500)  # se no dopo cinque secondi si ritira, e i suoi pulsanti con lei
    c = [n for n in ("Schermo intero",) if qui.aspetta_nome(s, n, 8)]
    if not c: return di("   nella barra non c'è «Schermo intero»: è l'app di prima")
    barra = lambda: qui.premi(s, "Esci da schermo intero" if piena(s) else "Schermo intero") and qui.muovi(5, 500)
    r = giri(4, "barra", s, barra); esito("intero: il collegamento va e torna sempre, col pulsante della barra", all(x is not None for t in r for x in t), r)
