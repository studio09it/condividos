"""Mac: il primo clic sulla finestra di chi riceve quando davanti c'è un'altra app (vedi acceptFirstClick in MainFlutterWindow.swift)."""
from base import *
import tappe_ricevo as tr


def finder(): subprocess.run(["open", "-a", "Finder"]); time.sleep(2)


def primo_clic(quando):
    r = tr.riceve(15, True); finder()
    if not r: return esito(f"primo clic, {quando}: c'è la striscia", False, tr.riceve())
    tr.premi(qui, r, "Apri i dettagli"); va = aspetta(lambda: tr.riceve(striscia=False), 4); qui.foto(f"primoclic-{quando}-striscia")
    esito(f"primo clic, {quando}: la striscia si apre subito", va, tr.riceve())
    if not va: tr.premi(qui, tr.riceve(), "Apri i dettagli"); esito(f"primo clic, {quando}: al secondo clic si apre", tr.riceve(6, False))
    r = tr.riceve(6, False); finder(); tr.premi(qui, r, "Chat"); va = tr.vede(qui, r, "Scrivi un messaggio", secondi=4) or qui.trova(r, "Invia"); qui.foto(f"primoclic-{quando}-grande")
    esito(f"primo clic, {quando}: anche in fondo alla finestra grande risponde subito", va)
    if qui.trova(r, "Chiudi la chat"): tr.premi(qui, r, "Chiudi la chat")


def prova():
    tr.principale = apri_app()["pid"]; tr.s = tr.entra(); primo_clic("con il Finder davanti")
