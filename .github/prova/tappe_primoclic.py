"""Mac: con un'altra app davanti, i pulsanti della finestra di chi riceve rispondono al primo clic (vedi acceptFirstClick in MainFlutterWindow.swift).
La copriva desktop_drop; e in alto, quindi su tutta la striscia, su macOS 15 la barra strumenti vuota dei semafori (31/12/2026: chi c'è sotto al mouse l'ha detto hitTest: con lldb, tappe_primoclicquindici.py nel commit e7fdf62)."""
from base import *
import tappe_ricevo as tr


def finder(): subprocess.run(["open", "-a", "Finder"]); time.sleep(2)


def clic(nome, fatto):
    """Un clic solo su [nome] con il Finder davanti; se non è entrato, un altro per andare avanti."""
    finder(); r = tr.riceve(); p = r and tr.quale(qui, r, nome)
    if not p: return esito(f"primo clic: c'è «{nome}»", False, r)
    qui.clic(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2); va = aspetta(fatto, 4); clic.n += 1; qui.foto(f"primoclic-{clic.n}-{nome}")
    esito(f"primo clic su «{nome}», con il Finder davanti", va, tr.riceve())
    if not va: tr.premi(qui, tr.riceve(), nome); aspetta(fatto, 6)
    time.sleep(1.5)


def trascina(x, y, dx, dy):
    """Col passo di una mano: mezzo secondo in tutto."""
    qui.muovi(x, y); time.sleep(.3); mani._mouse(mani.Q.kCGEventLeftMouseDown, x, y); time.sleep(.2)
    for i in range(1, 26): mani._mouse(mani.Q.kCGEventLeftMouseDragged, x + dx * i / 25, y + dy * i / 25); time.sleep(.02)
    time.sleep(.3); mani._mouse(mani.Q.kCGEventLeftMouseUp, x + dx, y + dy); time.sleep(1)


def sposta(quale):
    a = tr.riceve(); qui.misura(a, a["x"] - 300, a["y"], a["w"], a["h"])  # dal bordo dello schermo, e da quello di un'altra finestra, macOS trattiene ogni finestra, anche di TextEdit: 78 punti invece di 150 (tappe_bordo.py). Qui conta che si muova al primo colpo
    finder(); a = tr.riceve(); trascina(a["x"] + 230, a["y"] + 8, -150, 120); b = tr.riceve(); a, b = ((q["x"], q["y"], q["w"], q["h"]) for q in (a, b))
    esito(f"primo clic: con il Finder davanti {quale} si sposta trascinandola", -180 < b[0] - a[0] < -60 and 80 < b[1] - a[1] < 150 and a[2:] == b[2:], (a, b))


def prova():
    clic.n = 0; grande, striscia = lambda: tr.riceve(striscia=False), lambda: tr.riceve(striscia=True)
    tr.principale = apri_app()["pid"]; tr.s = tr.entra(); aspetta(grande, 15)  # appena nata è piccola come la striscia
    if not esito("primo clic: chi riceve si riduce a una striscia", aspetta(striscia, 20), tr.riceve()): return
    time.sleep(1.5); clic("Apri i dettagli", grande); clic("Chat", lambda: qui.trova(tr.riceve(), "Invia")); tr.premi(qui, tr.riceve(), "Chiudi la chat")
    for _ in range(2): clic("Riduci a una striscia", striscia); clic("Apri i dettagli", grande)
    sposta("la finestra grande"); clic("Riduci a una striscia", striscia); sposta("la striscia"); clic("Scollega", lambda: not (r := tr.riceve()) or tr.vede(qui, r, "è finito", secondi=1))
