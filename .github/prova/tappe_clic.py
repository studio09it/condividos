"""Solo Mac: gli stessi pulsanti della finestra del tunnel premuti tante volte, per contare i clic che vanno persi. Serve a confrontare due versioni:
il 2/1/2027 se n'era perso uno in ognuno di due giri, sempre mentre si apriva la finestra di chi riceve, che sullo stesso Mac passa davanti."""
from base import *
from tappe_terminale import *
import AppKit


def davanti():
    a = AppKit.NSWorkspace.sharedWorkspace().frontmostApplication(); return a.localizedName(), a.processIdentifier()


def conta(che, f, nome, fatto):
    prima = davanti(); qui.premi(f, nome); r = bool(aspetta(fatto, 6))
    if not r: di(f"   PERSO {che}: davanti prima {prima}, dopo {davanti()}, app {f['pid']}", [(x["titolo"][-28:], x["sopra"], x["x"], x["y"]) for x in qui.finestre()]); qui.foto(f"clic-perso-{che}-{int(time.time()) % 10000}")
    return r


def prova():
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777); (LAVORO / "ciao.txt").write_bytes(PAGINA); (LAVORO / "grosso.bin").write_bytes(GROSSO); apri_app()
    di_la, di_qui = libere(2); spegni = accendi(di_la); riga, copia = f"porta {di_la} dell'altro computer", f"Copia localhost:{di_qui}"
    f = apri("--port-forward"); aggiungi(f, di_qui, di_la); arriva(di_qui); time.sleep(8); copie, tolti, riaperte = [], [], []
    for i in range(12):  # chi riceve è già aperto e fermo
        appunti("vuoto"); copie.append(conta("copia", f, copia, lambda: appunti() == f"localhost:{di_qui}"))
        tolti.append(conta("togli", f, "Togli questo tunnel", lambda: not qui.trova(f, riga)))
        if tolti[-1]: aggiungi(f, di_qui, di_la); aspetta(lambda: qui.trova(f, riga), 8)
    for i in range(6):  # come nella prova del tunnel: il primo clic in una finestra appena riaperta, mentre si apre chi riceve
        chiudi(f); f = apri("--port-forward"); arriva(di_qui); riaperte.append(conta("riaperta", f, "Togli questo tunnel", lambda: not qui.trova(f, riga)))
        if riaperte[-1]: aggiungi(f, di_qui, di_la); aspetta(lambda: qui.trova(f, riga), 8)
    esito("clic: «Copia» risponde sempre", all(copie), f"{sum(copie)} su {len(copie)}"); esito("clic: la × toglie sempre il tunnel", all(tolti), f"{sum(tolti)} su {len(tolti)}")
    esito("clic: risponde anche appena riaperta", all(riaperte), f"{sum(riaperte)} su {len(riaperte)}"); chiudi(f); spegni()
